/**
 * Rido-O Cloud Functions (minimal, v1).
 *
 * What runs here — and only here:
 * 1. onRideRequestCreated: when a passenger creates a ride request,
 *    send an FCM push to the `drivers` topic so a closed driver app
 *    still alerts for the new request.
 * 2. weeklyBonusJob: every Monday 00:00 Asia/Karachi, pay the weekly
 *    bonus to drivers who met the admin-set ride target.
 *
 * Everything else (accepting offers, commission on completion,
 * deposit/withdrawal approval) runs inside Firestore transactions
 * in the app (lib/services/firebase_service.dart) so the ledger
 * always matches the balance.
 *
 * Deploy (Blaze plan required — only with the client's approval):
 *   firebase deploy --only functions
 * NOT deployed yet. Do not claim it is live.
 */
const {onDocumentCreated} = require("firebase-functions/v2/firestore");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();
const messaging = admin.messaging();

exports.onRideRequestCreated = onDocumentCreated(
  "rideRequests/{requestId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const req = snap.data();
    await messaging.send({
      topic: "drivers",
      notification: {
        title: "New ride request",
        body: `${req.vehicleType} ride: ${req.pickup.address} → ${req.drop.address} — offered Rs ${req.offeredFare}`,
      },
      data: {requestId: event.params.requestId, type: "ride_request"},
    });
  },
);

exports.weeklyBonusJob = onSchedule(
  {schedule: "0 0 * * 1", timeZone: "Asia/Karachi"},
  async () => {
    const settingsSnap = await db.collection("settings").doc("app").get();
    const settings = settingsSnap.data() || {};
    const target = settings.weeklyBonusTarget || 0;
    const bonus = settings.weeklyBonusAmount || 0;
    if (!target || !bonus) return; // admin has not set a bonus yet

    const weekAgo = admin.firestore.Timestamp.fromMillis(
      Date.now() - 7 * 24 * 60 * 60 * 1000,
    );
    const drivers = await db.collection("drivers").get();
    for (const driverDoc of drivers.docs) {
      const rides = await db
        .collection("rides")
        .where("driverId", "==", driverDoc.id)
        .where("state", "==", "completed")
        .where("completedAt", ">=", weekAgo)
        .get();
      if (rides.size < target) continue;
      const walletRef = db.collection("wallets").doc(driverDoc.id);
      await db.runTransaction(async (tx) => {
        const wallet = await tx.get(walletRef);
        const balance = (wallet.data() && wallet.data().balance) || 0;
        const held = (wallet.data() && wallet.data().held) || 0;
        tx.set(walletRef, {balance: balance + bonus, held}, {merge: true});
        tx.set(walletRef.collection("transactions").doc(), {
          type: "bonus",
          amount: bonus,
          balanceAfter: balance + bonus,
          refId: null,
          note: `Weekly bonus — ${rides.size} rides (target ${target})`,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      });
    }
  },
);
