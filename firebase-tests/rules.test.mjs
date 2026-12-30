import { describe, it, before, after, beforeEach } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from "@firebase/rules-unit-testing";
import {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  collection,
  addDoc,
  Timestamp,
  serverTimestamp,
} from "firebase/firestore";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rules = fs.readFileSync(path.join(__dirname, "..", "firestore.rules"), "utf8");

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: "demo-two-person-chat",
    firestore: { rules },
  });
});

after(async () => {
  await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

async function seedActiveRoom(roomId = "room1") {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "rooms", roomId), {
      creatorId: "alice",
      memberIds: ["alice", "bob"],
      memberNames: { alice: "Alice", bob: "Bob" },
      expiryDuration: "24h",
      roomStatus: "active",
      inviteCode: "ABCD2345",
      pendingUserId: null,
      pendingUserName: null,
      blockedBy: null,
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    });
  });
}

describe("Two-person room Firestore security rules", () => {
  it("allows Alice to create a room and Bob to request entry via invite code", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    const bobDb = testEnv.authenticatedContext("bob").firestore();

    await assertSucceeds(
      setDoc(doc(aliceDb, "rooms", "room1"), {
        creatorId: "alice",
        memberIds: ["alice"],
        memberNames: { alice: "Alice" },
        expiryDuration: "24h",
        roomStatus: "waiting",
        inviteCode: "ABCD2345",
        pendingUserId: null,
        pendingUserName: null,
        blockedBy: null,
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      })
    );

    await assertSucceeds(
      setDoc(doc(aliceDb, "invites", "ABCD2345"), {
        roomId: "room1",
        creatorId: "alice",
        active: true,
        createdAt: serverTimestamp(),
      })
    );

    // Bob can look up the invite, then submit a join request WITHOUT reading the room first.
    await assertSucceeds(getDoc(doc(bobDb, "invites", "ABCD2345")));
    await assertFails(getDoc(doc(bobDb, "rooms", "room1")));
    await assertSucceeds(
      updateDoc(doc(bobDb, "rooms", "room1"), {
        pendingUserId: "bob",
        pendingUserName: "Bob",
        roomStatus: "pending_approval",
        updatedAt: serverTimestamp(),
      })
    );

    // Alice approves Bob -> exactly 2 members, active.
    await assertSucceeds(
      updateDoc(doc(aliceDb, "rooms", "room1"), {
        memberIds: ["alice", "bob"],
        memberNames: { alice: "Alice", bob: "Bob" },
        pendingUserId: null,
        pendingUserName: null,
        roomStatus: "active",
        updatedAt: serverTimestamp(),
      })
    );
  });

  it("denies a third unauthorized account from reading room or messages", async () => {
    await seedActiveRoom("room1");
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "rooms", "room1", "messages", "m1"), {
        senderId: "alice",
        messageType: "text",
        content: "Private hello",
        createdAt: Timestamp.now(),
        expiresAt: Timestamp.fromMillis(Date.now() + 3600 * 1000),
        deletedAt: null,
        deletedFor: [],
        readBy: ["alice"],
      });
    });

    const eveDb = testEnv.authenticatedContext("eve").firestore();
    await assertFails(getDoc(doc(eveDb, "rooms", "room1")));
    await assertFails(getDoc(doc(eveDb, "rooms", "room1", "messages", "m1")));
    await assertFails(
      addDoc(collection(eveDb, "rooms", "room1", "messages"), {
        senderId: "eve",
        messageType: "text",
        content: "Intrusion",
        createdAt: serverTimestamp(),
        expiresAt: Timestamp.fromMillis(Date.now() + 3600 * 1000),
        deletedAt: null,
        deletedFor: [],
        readBy: ["eve"],
      })
    );
  });

  it("prevents adding a third member or spoofing senderId", async () => {
    await seedActiveRoom("room1");
    const aliceDb = testEnv.authenticatedContext("alice").firestore();

    // Cannot add Eve as a 3rd member.
    await assertFails(
      updateDoc(doc(aliceDb, "rooms", "room1"), {
        memberIds: ["alice", "bob", "eve"],
      })
    );

    // Alice cannot spoof Bob as senderId.
    await assertFails(
      addDoc(collection(aliceDb, "rooms", "room1", "messages"), {
        senderId: "bob",
        messageType: "text",
        content: "Spoofed message",
        createdAt: serverTimestamp(),
        expiresAt: Timestamp.fromMillis(Date.now() + 3600 * 1000),
        deletedAt: null,
        deletedFor: [],
        readBy: ["alice"],
      })
    );
  });

  it("allows valid expiring message creation and blocks missing expiry when 24h is active", async () => {
    await seedActiveRoom("room1");
    const aliceDb = testEnv.authenticatedContext("alice").firestore();

    await assertSucceeds(
      addDoc(collection(aliceDb, "rooms", "room1", "messages"), {
        senderId: "alice",
        messageType: "text",
        content: "Hello Bob",
        createdAt: serverTimestamp(),
        expiresAt: Timestamp.fromMillis(Date.now() + 24 * 3600 * 1000),
        deletedAt: null,
        deletedFor: [],
        readBy: ["alice"],
      })
    );

    // Missing expiry (null) must fail while room expiryDuration is '24h'.
    const res = addDoc(collection(aliceDb, "rooms", "room1", "messages"), {
      senderId: "alice",
      messageType: "text",
      content: "Bypass expiry",
      createdAt: serverTimestamp(),
      expiresAt: null,
      deletedAt: null,
      deletedFor: [],
      readBy: ["alice"],
    });
    await assertFails(res);
    assert.ok(true);
  });
});
