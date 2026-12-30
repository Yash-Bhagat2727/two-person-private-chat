import { initializeApp } from "firebase-admin/app";
import { getFirestore, Timestamp, FieldValue } from "firebase-admin/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";

initializeApp();
const db = getFirestore();

const MAX_BATCH_DELETE = 400;

/**
 * Enforces message expiry on the server (in addition to Firestore TTL policy).
 * Never logs message contents, sender IDs, or personal details.
 */
export const cleanupExpiredMessages = onSchedule(
  {
    schedule: "every 15 minutes",
    timeZone: "Etc/UTC",
    retryCount: 2,
  },
  async () => {
    const now = Timestamp.now();
    let totalDeleted = 0;

    while (true) {
      const snapshot = await db
        .collectionGroup("messages")
        .where("expiresAt", "<=", now)
        .limit(MAX_BATCH_DELETE)
        .get();

      if (snapshot.empty) {
        break;
      }

      const batch = db.batch();
      for (const doc of snapshot.docs) {
        batch.delete(doc.ref);
      }
      await batch.commit();
      totalDeleted += snapshot.size;

      if (snapshot.size < MAX_BATCH_DELETE) {
        break;
      }
    }

    if (totalDeleted > 0) {
      logger.info("Expired messages removed.", { count: totalDeleted });
    }
  }
);

/**
 * Handles a user's explicit request to remove their profile data and disconnect
 * from their private room. Backups and provider logs may follow separate
 * platform retention schedules.
 */
export const requestAccountDataDeletion = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in before requesting deletion.");
  }

  const uid = request.auth.uid;
  const userRef = db.collection("users").doc(uid);
  const userSnap = await userRef.get();
  const activeRoomId = userSnap.data()?.activeRoomId as string | undefined;

  const batch = db.batch();

  if (activeRoomId) {
    const roomRef = db.collection("rooms").doc(activeRoomId);
    const roomSnap = await roomRef.get();
    const roomData = roomSnap.data();

    if (roomSnap.exists && Array.isArray(roomData?.memberIds) && roomData.memberIds.includes(uid)) {
      batch.update(roomRef, {
        roomStatus: "disconnected",
        blockedBy: uid,
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
  }

  // Delete active invite codes created by this user.
  const invitesSnap = await db
    .collection("invites")
    .where("creatorId", "==", uid)
    .get();
  for (const invite of invitesSnap.docs) {
    batch.delete(invite.ref);
  }

  // Remove the user profile document.
  batch.delete(userRef);

  await batch.commit();
  logger.info("Account data deletion processed.");

  return { status: "deleted" };
});
