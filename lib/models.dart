import 'package:cloud_firestore/cloud_firestore.dart';

/// Data model for Rido-O v1. Firestore collections (SRS §14):
/// users, drivers, wallets/{uid}/transactions, rideRequests (+offers),
/// rides, savedPlaces/{uid}/items, complaints, depositRequests,
/// withdrawalRequests, sosEvents, notifications/{uid}/items,
/// settings/app, fuelPrices/{date}, referrals, auditLogs.
/// Nothing here is demo data — every record is created by a real user
/// action or an admin action and stored in Firestore.

Timestamp? _ts(dynamic v) => v is Timestamp ? v : null;
DateTime? _date(dynamic v) => _ts(v)?.toDate();
Map<String, dynamic> _map(dynamic v) =>
    v is Map<String, dynamic> ? v : <String, dynamic>{};

/// Vehicle types and their fares (SRS §4). Single source of truth —
/// no fare constant is duplicated anywhere else in the app.
enum VehicleType { bike, scooty, rickshaw, carMini, carSedan }

extension VehicleTypeData on VehicleType {
  String get label {
    switch (this) {
      case VehicleType.bike:
        return 'Bike';
      case VehicleType.scooty:
        return 'Scooty';
      case VehicleType.rickshaw:
        return 'Rickshaw';
      case VehicleType.carMini:
        return 'Car Mini';
      case VehicleType.carSedan:
        return 'Car Sedan';
    }
  }

  /// Base fare in Rs.
  int get baseFare {
    switch (this) {
      case VehicleType.bike:
      case VehicleType.scooty:
        return 60;
      case VehicleType.rickshaw:
        return 80;
      case VehicleType.carMini:
        return 120;
      case VehicleType.carSedan:
        return 150;
    }
  }

  /// Per-km rate in Rs.
  int get perKm {
    switch (this) {
      case VehicleType.bike:
      case VehicleType.scooty:
        return 30;
      case VehicleType.rickshaw:
        return 40;
      case VehicleType.carMini:
        return 60;
      case VehicleType.carSedan:
        return 100;
    }
  }

  /// Example models shown at registration.
  String get examples {
    switch (this) {
      case VehicleType.bike:
        return '70cc, 125cc motorcycles';
      case VehicleType.scooty:
        return 'Scooters — same fare as Bike';
      case VehicleType.rickshaw:
        return 'Auto rickshaw';
      case VehicleType.carMini:
        return 'Alto, Mehran, Wagon R, Cultus';
      case VehicleType.carSedan:
        return 'Corolla, Civic, Yaris, City';
    }
  }

  String get id => name;

  static VehicleType fromId(String id) => VehicleType.values
      .firstWhere((v) => v.name == id, orElse: () => VehicleType.bike);
}

class LatLngPoint {
  final double lat;
  final double lng;
  final String address;

  const LatLngPoint({
    required this.lat,
    required this.lng,
    required this.address,
  });

  Map<String, dynamic> toMap() => {'lat': lat, 'lng': lng, 'address': address};

  factory LatLngPoint.fromMap(Map<String, dynamic> m) => LatLngPoint(
        lat: (m['lat'] as num?)?.toDouble() ?? 0,
        lng: (m['lng'] as num?)?.toDouble() ?? 0,
        address: m['address'] as String? ?? '',
      );
}

class AppUser {
  final String uid;
  // Active role: 'rider' | 'driver'. ('admin' exists only on
  // legacy user documents — the Admin app is separate.) This is
  // the mode the app currently opens in.
  final String role;
  /// Every role this account holds. One Firebase Auth account per
  /// phone number can be BOTH a passenger and a driver — the
  /// second sign-up attaches the new role to the same account
  /// instead of failing with email-already-in-use.
  final List<String> roles;
  final String phone;
  final String name;
  final String surname;
  final String email;
  final String gender; // 'Male' | 'Female'
  final String? photoUrl;
  final String language;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final String status; // 'active' | 'blocked'
  final String pin; // 4-digit account PIN, set at sign-up
  final DateTime? createdAt;

  AppUser({
    required this.uid,
    required this.role,
    List<String>? roles,
    required this.phone,
    required this.name,
    this.surname = '',
    this.email = '',
    required this.gender,
    this.photoUrl,
    this.language = 'en',
    this.emergencyContactName = '',
    this.emergencyContactPhone = '',
    this.status = 'active',
    this.pin = '',
    this.createdAt,
  }) : roles = roles ?? [role];

  bool hasRole(String r) => roles.contains(r);
  bool get isRider => hasRole('rider');
  bool get isDriver => hasRole('driver');

  AppUser copyWith({
    String? role,
    List<String>? roles,
    String? phone,
    String? name,
    String? surname,
    String? email,
    String? gender,
    String? photoUrl,
    String? language,
    String? emergencyContactName,
    String? emergencyContactPhone,
    String? status,
    String? pin,
    DateTime? createdAt,
  }) =>
      AppUser(
        uid: uid,
        role: role ?? this.role,
        roles: roles ?? this.roles,
        phone: phone ?? this.phone,
        name: name ?? this.name,
        surname: surname ?? this.surname,
        email: email ?? this.email,
        gender: gender ?? this.gender,
        photoUrl: photoUrl ?? this.photoUrl,
        language: language ?? this.language,
        emergencyContactName:
            emergencyContactName ?? this.emergencyContactName,
        emergencyContactPhone:
            emergencyContactPhone ?? this.emergencyContactPhone,
        status: status ?? this.status,
        pin: pin ?? this.pin,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toMap() => {
        'role': role,
        'roles': roles,
        'phone': phone,
        'name': name,
        'surname': surname,
        'email': email,
        'gender': gender,
        'photoUrl': photoUrl,
        'language': language,
        'emergencyContact': {
          'name': emergencyContactName,
          'phone': emergencyContactPhone,
        },
        'status': status,
        'pin': pin,
        'createdAt': createdAt == null
            ? FieldValue.serverTimestamp()
            : Timestamp.fromDate(createdAt!),
      };

  factory AppUser.fromMap(String uid, Map<String, dynamic> m) {
    final ec = _map(m['emergencyContact']);
    final storedRole = m['role'] as String? ?? 'rider';
    final rawRoles = m['roles'];
    final List<String> parsedRoles;
    if (rawRoles is List) {
      parsedRoles =
          rawRoles.map((r) => r.toString()).toList();
    } else {
      // Old documents only have `role` — derive the list from it.
      parsedRoles = [storedRole];
    }
    return AppUser(
      uid: uid,
      role: storedRole,
      roles: parsedRoles.isEmpty ? [storedRole] : parsedRoles,
      phone: m['phone'] as String? ?? '',
      name: m['name'] as String? ?? '',
      surname: m['surname'] as String? ?? '',
      email: m['email'] as String? ?? '',
      gender: m['gender'] as String? ?? '',
      photoUrl: m['photoUrl'] as String?,
      language: m['language'] as String? ?? 'en',
      emergencyContactName: ec['name'] as String? ?? '',
      emergencyContactPhone: ec['phone'] as String? ?? '',
      status: m['status'] as String? ?? 'active',
      pin: m['pin'] as String? ?? '',
      createdAt: _date(m['createdAt']),
    );
  }
}

class DriverProfile {
  final String uid;
  final String status; // pending | approved | rejected | suspended
  final String? rejectReason;
  final String gender;
  final VehicleType vehicleType;
  final String make;
  final String model;
  final String plate;
  final String colour;
  final Map<String, String> documents; // kind -> download URL
  final double rating;
  final int ratingCount;
  final int totalRides;
  final bool isOnline;
  final bool womenOnlyPassengers;
  final double? lat;
  final double? lng;
  final String? geohash;

  DriverProfile({
    required this.uid,
    required this.status,
    this.rejectReason,
    required this.gender,
    required this.vehicleType,
    required this.make,
    required this.model,
    required this.plate,
    required this.colour,
    Map<String, String>? documents,
    this.rating = 0,
    this.ratingCount = 0,
    this.totalRides = 0,
    this.isOnline = false,
    this.womenOnlyPassengers = false,
    this.lat,
    this.lng,
    this.geohash,
  }) : documents = documents ?? {};

  DriverProfile copyWith({
    String? status,
    String? rejectReason,
    String? gender,
    VehicleType? vehicleType,
    String? make,
    String? model,
    String? plate,
    String? colour,
    Map<String, String>? documents,
    double? rating,
    int? ratingCount,
    int? totalRides,
    bool? isOnline,
    bool? womenOnlyPassengers,
    double? lat,
    double? lng,
    String? geohash,
  }) =>
      DriverProfile(
        uid: uid,
        status: status ?? this.status,
        rejectReason: rejectReason ?? this.rejectReason,
        gender: gender ?? this.gender,
        vehicleType: vehicleType ?? this.vehicleType,
        make: make ?? this.make,
        model: model ?? this.model,
        plate: plate ?? this.plate,
        colour: colour ?? this.colour,
        documents: documents ?? this.documents,
        rating: rating ?? this.rating,
        ratingCount: ratingCount ?? this.ratingCount,
        totalRides: totalRides ?? this.totalRides,
        isOnline: isOnline ?? this.isOnline,
        womenOnlyPassengers: womenOnlyPassengers ?? this.womenOnlyPassengers,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        geohash: geohash ?? this.geohash,
      );

  Map<String, dynamic> toMap() => {
        'status': status,
        'rejectReason': rejectReason,
        'gender': gender,
        'vehicle': {
          'type': vehicleType.name,
          'make': make,
          'model': model,
          'plate': plate,
          'colour': colour,
        },
        'documents': documents,
        'rating': rating,
        'ratingCount': ratingCount,
        'totalRides': totalRides,
        'isOnline': isOnline,
        'womenOnlyPassengers': womenOnlyPassengers,
        'location': {
          'lat': lat,
          'lng': lng,
          'geohash': geohash,
          'updatedAt': FieldValue.serverTimestamp(),
        },
      };

  factory DriverProfile.fromMap(String uid, Map<String, dynamic> m) {
    final v = _map(m['vehicle']);
    final loc = _map(m['location']);
    final docs = _map(m['documents']);
    return DriverProfile(
      uid: uid,
      status: m['status'] as String? ?? 'pending',
      rejectReason: m['rejectReason'] as String?,
      gender: m['gender'] as String? ?? '',
      vehicleType: VehicleTypeData.fromId(v['type'] as String? ?? 'bike'),
      make: v['make'] as String? ?? '',
      model: v['model'] as String? ?? '',
      plate: v['plate'] as String? ?? '',
      colour: v['colour'] as String? ?? '',
      documents: docs.map((k, val) => MapEntry(k, val.toString())),
      rating: (m['rating'] as num?)?.toDouble() ?? 0,
      ratingCount: (m['ratingCount'] as num?)?.toInt() ?? 0,
      totalRides: (m['totalRides'] as num?)?.toInt() ?? 0,
      isOnline: m['isOnline'] as bool? ?? false,
      womenOnlyPassengers: m['womenOnlyPassengers'] as bool? ?? false,
      lat: (loc['lat'] as num?)?.toDouble(),
      lng: (loc['lng'] as num?)?.toDouble(),
      geohash: loc['geohash'] as String?,
    );
  }
}

class RideRequest {
  final String id;
  final String passengerId;
  final LatLngPoint pickup;
  final LatLngPoint drop;
  final VehicleType vehicleType;
  final double distanceKm;
  final int suggestedFare;
  final int offeredFare;
  final bool womenOnly;
  final bool maleFallbackAllowed;
  final String status; // requested | offers_open | accepted | expired
  final DateTime? expiresAt;
  final DateTime? createdAt;

  RideRequest({
    required this.id,
    required this.passengerId,
    required this.pickup,
    required this.drop,
    required this.vehicleType,
    required this.distanceKm,
    required this.suggestedFare,
    required this.offeredFare,
    this.womenOnly = false,
    this.maleFallbackAllowed = false,
    this.status = 'requested',
    this.expiresAt,
    this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'passengerId': passengerId,
        'pickup': pickup.toMap(),
        'drop': drop.toMap(),
        'vehicleType': vehicleType.name,
        'distanceKm': distanceKm,
        'suggestedFare': suggestedFare,
        'offeredFare': offeredFare,
        'womenOnly': womenOnly,
        'maleFallbackAllowed': maleFallbackAllowed,
        'status': status,
        'expiresAt': expiresAt == null ? null : Timestamp.fromDate(expiresAt!),
        'createdAt': FieldValue.serverTimestamp(),
      };

  factory RideRequest.fromMap(String id, Map<String, dynamic> m) => RideRequest(
        id: id,
        passengerId: m['passengerId'] as String? ?? '',
        pickup: LatLngPoint.fromMap(_map(m['pickup'])),
        drop: LatLngPoint.fromMap(_map(m['drop'])),
        vehicleType:
            VehicleTypeData.fromId(m['vehicleType'] as String? ?? 'bike'),
        distanceKm: (m['distanceKm'] as num?)?.toDouble() ?? 0,
        suggestedFare: (m['suggestedFare'] as num?)?.toInt() ?? 0,
        offeredFare: (m['offeredFare'] as num?)?.toInt() ?? 0,
        womenOnly: m['womenOnly'] as bool? ?? false,
        maleFallbackAllowed: m['maleFallbackAllowed'] as bool? ?? false,
        status: m['status'] as String? ?? 'requested',
        expiresAt: _date(m['expiresAt']),
        createdAt: _date(m['createdAt']),
      );
}

class Offer {
  final String id;
  final String driverId;
  final String driverName;
  final double driverRating;
  final int driverRides;
  final String vehicleLabel;
  final String plate;
  final int etaMinutes;
  final int fare;
  final String type; // accept | counter
  final DateTime? expiresAt;
  final String status; // open | accepted | cancelled | expired

  Offer({
    required this.id,
    required this.driverId,
    required this.driverName,
    required this.driverRating,
    required this.driverRides,
    required this.vehicleLabel,
    required this.plate,
    required this.etaMinutes,
    required this.fare,
    required this.type,
    this.expiresAt,
    this.status = 'open',
  });

  Map<String, dynamic> toMap() => {
        'driverId': driverId,
        'driverName': driverName,
        'driverRating': driverRating,
        'driverRides': driverRides,
        'vehicleLabel': vehicleLabel,
        'plate': plate,
        'etaMinutes': etaMinutes,
        'fare': fare,
        'type': type,
        'expiresAt': expiresAt == null ? null : Timestamp.fromDate(expiresAt!),
        'status': status,
        'createdAt': FieldValue.serverTimestamp(),
      };

  factory Offer.fromMap(String id, Map<String, dynamic> m) => Offer(
        id: id,
        driverId: m['driverId'] as String? ?? '',
        driverName: m['driverName'] as String? ?? '',
        driverRating: (m['driverRating'] as num?)?.toDouble() ?? 0,
        driverRides: (m['driverRides'] as num?)?.toInt() ?? 0,
        vehicleLabel: m['vehicleLabel'] as String? ?? '',
        plate: m['plate'] as String? ?? '',
        etaMinutes: (m['etaMinutes'] as num?)?.toInt() ?? 0,
        fare: (m['fare'] as num?)?.toInt() ?? 0,
        type: m['type'] as String? ?? 'accept',
        expiresAt: _date(m['expiresAt']),
        status: m['status'] as String? ?? 'open',
      );
}

class Ride {
  final String id;
  final String requestId;
  final String passengerId;
  final String driverId;
  final String driverName;
  final String vehicleLabel;
  final String plate;
  final int agreedFare;
  final int commission;
  final String state; // accepted | driver_en_route | arrived |
  // in_progress | completed | cancelled_by_passenger |
  // cancelled_by_driver | expired | no_show
  final LatLngPoint pickup;
  final LatLngPoint drop;
  final String? cancelReason;
  final String? cancelledBy;
  final int? passengerRating; // passenger rates driver
  final int? driverRating; // driver rates passenger
  final DateTime? createdAt;
  final DateTime? completedAt;

  Ride({
    required this.id,
    required this.requestId,
    required this.passengerId,
    required this.driverId,
    required this.driverName,
    required this.vehicleLabel,
    required this.plate,
    required this.agreedFare,
    required this.commission,
    required this.state,
    required this.pickup,
    required this.drop,
    this.cancelReason,
    this.cancelledBy,
    this.passengerRating,
    this.driverRating,
    this.createdAt,
    this.completedAt,
  });

  int get driverKeeps => agreedFare - commission;

  Map<String, dynamic> toMap() => {
        'requestId': requestId,
        'passengerId': passengerId,
        'driverId': driverId,
        'driverName': driverName,
        'vehicleLabel': vehicleLabel,
        'plate': plate,
        'agreedFare': agreedFare,
        'commission': commission,
        'state': state,
        'pickup': pickup.toMap(),
        'drop': drop.toMap(),
        'cancelReason': cancelReason,
        'cancelledBy': cancelledBy,
        'passengerRating': passengerRating,
        'driverRating': driverRating,
        'createdAt': FieldValue.serverTimestamp(),
        'completedAt':
            completedAt == null ? null : Timestamp.fromDate(completedAt!),
      };

  factory Ride.fromMap(String id, Map<String, dynamic> m) => Ride(
        id: id,
        requestId: m['requestId'] as String? ?? '',
        passengerId: m['passengerId'] as String? ?? '',
        driverId: m['driverId'] as String? ?? '',
        driverName: m['driverName'] as String? ?? '',
        vehicleLabel: m['vehicleLabel'] as String? ?? '',
        plate: m['plate'] as String? ?? '',
        agreedFare: (m['agreedFare'] as num?)?.toInt() ?? 0,
        commission: (m['commission'] as num?)?.toInt() ?? 0,
        state: m['state'] as String? ?? 'accepted',
        pickup: LatLngPoint.fromMap(_map(m['pickup'])),
        drop: LatLngPoint.fromMap(_map(m['drop'])),
        cancelReason: m['cancelReason'] as String?,
        cancelledBy: m['cancelledBy'] as String?,
        passengerRating: (m['passengerRating'] as num?)?.toInt(),
        driverRating: (m['driverRating'] as num?)?.toInt(),
        createdAt: _date(m['createdAt']),
        completedAt: _date(m['completedAt']),
      );
}

class WalletTransaction {
  final String id;
  final String type; // deposit | withdrawal | commission | bonus |
  // referral | adjustment
  final int amount; // signed: + credit, - debit
  final int balanceAfter;
  final String? refId;
  final String? note;
  final DateTime? createdAt;

  WalletTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    this.refId,
    this.note,
    this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'type': type,
        'amount': amount,
        'balanceAfter': balanceAfter,
        'refId': refId,
        'note': note,
        'createdAt': FieldValue.serverTimestamp(),
      };

  factory WalletTransaction.fromMap(String id, Map<String, dynamic> m) =>
      WalletTransaction(
        id: id,
        type: m['type'] as String? ?? '',
        amount: (m['amount'] as num?)?.toInt() ?? 0,
        balanceAfter: (m['balanceAfter'] as num?)?.toInt() ?? 0,
        refId: m['refId'] as String?,
        note: m['note'] as String?,
        createdAt: _date(m['createdAt']),
      );
}

class SavedPlace {
  final String id;
  final String label;
  final String address;
  final double lat;
  final double lng;

  SavedPlace({
    required this.id,
    required this.label,
    required this.address,
    required this.lat,
    required this.lng,
  });

  Map<String, dynamic> toMap() => {
        'label': label,
        'address': address,
        'lat': lat,
        'lng': lng,
      };

  factory SavedPlace.fromMap(String id, Map<String, dynamic> m) => SavedPlace(
        id: id,
        label: m['label'] as String? ?? '',
        address: m['address'] as String? ?? '',
        lat: (m['lat'] as num?)?.toDouble() ?? 0,
        lng: (m['lng'] as num?)?.toDouble() ?? 0,
      );
}

class Complaint {
  final String id;
  final String rideId;
  final String fromUserId;
  final String againstUserId;
  final String type;
  final String text;
  final String status; // Open | In Progress | Resolved
  final String adminNotes;
  final DateTime? createdAt;

  Complaint({
    required this.id,
    required this.rideId,
    required this.fromUserId,
    required this.againstUserId,
    required this.type,
    required this.text,
    this.status = 'Open',
    this.adminNotes = '',
    this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'rideId': rideId,
        'fromUserId': fromUserId,
        'againstUserId': againstUserId,
        'type': type,
        'text': text,
        'status': status,
        'adminNotes': adminNotes,
        'createdAt': FieldValue.serverTimestamp(),
      };

  factory Complaint.fromMap(String id, Map<String, dynamic> m) => Complaint(
        id: id,
        rideId: m['rideId'] as String? ?? '',
        fromUserId: m['fromUserId'] as String? ?? '',
        againstUserId: m['againstUserId'] as String? ?? '',
        type: m['type'] as String? ?? '',
        text: m['text'] as String? ?? '',
        status: m['status'] as String? ?? 'Open',
        adminNotes: m['adminNotes'] as String? ?? '',
        createdAt: _date(m['createdAt']),
      );
}

class DepositRequest {
  final String id;
  final String driverId;
  final int amount;
  final String slipUrl;
  final String status; // pending | approved | rejected
  final String? reason;
  final DateTime? createdAt;

  DepositRequest({
    required this.id,
    required this.driverId,
    required this.amount,
    required this.slipUrl,
    this.status = 'pending',
    this.reason,
    this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'driverId': driverId,
        'amount': amount,
        'slipUrl': slipUrl,
        'status': status,
        'reason': reason,
        'createdAt': FieldValue.serverTimestamp(),
      };

  factory DepositRequest.fromMap(String id, Map<String, dynamic> m) =>
      DepositRequest(
        id: id,
        driverId: m['driverId'] as String? ?? '',
        amount: (m['amount'] as num?)?.toInt() ?? 0,
        slipUrl: m['slipUrl'] as String? ?? '',
        status: m['status'] as String? ?? 'pending',
        reason: m['reason'] as String?,
        createdAt: _date(m['createdAt']),
      );
}

class WithdrawalRequest {
  final String id;
  final String driverId;
  final String bank;
  final String accountName;
  final String accountNumber;
  final int amount;
  final String status; // pending | paid | rejected
  final String? paidRef;
  final String? reason;
  final DateTime? createdAt;

  WithdrawalRequest({
    required this.id,
    required this.driverId,
    required this.bank,
    required this.accountName,
    required this.accountNumber,
    required this.amount,
    this.status = 'pending',
    this.paidRef,
    this.reason,
    this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'driverId': driverId,
        'bank': bank,
        'accountName': accountName,
        'accountNumber': accountNumber,
        'amount': amount,
        'status': status,
        'paidRef': paidRef,
        'reason': reason,
        'createdAt': FieldValue.serverTimestamp(),
      };

  factory WithdrawalRequest.fromMap(String id, Map<String, dynamic> m) =>
      WithdrawalRequest(
        id: id,
        driverId: m['driverId'] as String? ?? '',
        bank: m['bank'] as String? ?? '',
        accountName: m['accountName'] as String? ?? '',
        accountNumber: m['accountNumber'] as String? ?? '',
        amount: (m['amount'] as num?)?.toInt() ?? 0,
        status: m['status'] as String? ?? 'pending',
        paidRef: m['paidRef'] as String?,
        reason: m['reason'] as String?,
        createdAt: _date(m['createdAt']),
      );
}

class SosEvent {
  final String id;
  final String? rideId;
  final String userId;
  final double lat;
  final double lng;
  final String status; // active | resolved
  final DateTime? createdAt;

  SosEvent({
    required this.id,
    this.rideId,
    required this.userId,
    required this.lat,
    required this.lng,
    this.status = 'active',
    this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'rideId': rideId,
        'userId': userId,
        'location': {'lat': lat, 'lng': lng},
        'status': status,
        'createdAt': FieldValue.serverTimestamp(),
      };

  factory SosEvent.fromMap(String id, Map<String, dynamic> m) {
    final loc = _map(m['location']);
    return SosEvent(
      id: id,
      rideId: m['rideId'] as String?,
      userId: m['userId'] as String? ?? '',
      lat: (loc['lat'] as num?)?.toDouble() ?? 0,
      lng: (loc['lng'] as num?)?.toDouble() ?? 0,
      status: m['status'] as String? ?? 'active',
      createdAt: _date(m['createdAt']),
    );
  }
}

/// Admin settings, document `settings/app`.
/// Single source of truth for every tunable value in the app.
class Settings {
  final int commissionPct; // default 20 (driver keeps 80%)
  // Minimum wallet balance a driver needs to go online, by vehicle:
  // Bike / Scooty / Rickshaw Rs 200, Car (Mini / Sedan) Rs 500.
  final int minWalletBalanceBike;
  final int minWalletBalanceCar;
  final int requestExpirySec;
  final int offerExpirySec;
  final int popupCountdownSec;
  final double searchRadiusKm;
  final double radarRadiusKm;
  final int womenOnlyWaitSec;
  final int offerFloorPct;
  final int minFare;
  final bool surgeEnabled;
  final double surgeMultiplier;
  final double ratingThreshold;
  final int minRatingsBeforeSuspension;
  final int weeklyBonusTarget;
  final int weeklyBonusAmount;
  final int referralReward;
  final int rideHistoryRetentionDays;
  final String supportPhone;
  final String supportWhatsapp;
  final String bankName;
  final String bankAccountTitle;
  final String bankAccountNumber;

  const Settings({
    this.commissionPct = 20,
    this.minWalletBalanceBike = 200,
    this.minWalletBalanceCar = 500,
    this.requestExpirySec = 180,
    this.offerExpirySec = 60,
    this.popupCountdownSec = 30,
    this.searchRadiusKm = 3,
    this.radarRadiusKm = 5,
    this.womenOnlyWaitSec = 60,
    this.offerFloorPct = 70,
    this.minFare = 150,
    this.surgeEnabled = false,
    this.surgeMultiplier = 1.0,
    this.ratingThreshold = 3.0,
    this.minRatingsBeforeSuspension = 10,
    this.weeklyBonusTarget = 0,
    this.weeklyBonusAmount = 0,
    this.referralReward = 500,
    this.rideHistoryRetentionDays = 365,
    this.supportPhone = '',
    this.supportWhatsapp = '',
    this.bankName = '',
    this.bankAccountTitle = '',
    this.bankAccountNumber = '',
  });

  /// Minimum wallet balance needed to go online for a vehicle type.
  int minBalanceFor(VehicleType type) {
    switch (type) {
      case VehicleType.bike:
      case VehicleType.scooty:
      case VehicleType.rickshaw:
        return minWalletBalanceBike;
      case VehicleType.carMini:
      case VehicleType.carSedan:
        return minWalletBalanceCar;
    }
  }

  Map<String, dynamic> toMap() => {
        'commissionPct': commissionPct,
        'minWalletBalanceBike': minWalletBalanceBike,
        'minWalletBalanceCar': minWalletBalanceCar,
        'requestExpirySec': requestExpirySec,
        'offerExpirySec': offerExpirySec,
        'popupCountdownSec': popupCountdownSec,
        'searchRadiusKm': searchRadiusKm,
        'radarRadiusKm': radarRadiusKm,
        'womenOnlyWaitSec': womenOnlyWaitSec,
        'offerFloorPct': offerFloorPct,
        'minFare': minFare,
        'surgeEnabled': surgeEnabled,
        'surgeMultiplier': surgeMultiplier,
        'ratingThreshold': ratingThreshold,
        'minRatingsBeforeSuspension': minRatingsBeforeSuspension,
        'weeklyBonusTarget': weeklyBonusTarget,
        'weeklyBonusAmount': weeklyBonusAmount,
        'referralReward': referralReward,
        'rideHistoryRetentionDays': rideHistoryRetentionDays,
        'supportPhone': supportPhone,
        'supportWhatsapp': supportWhatsapp,
        'bankName': bankName,
        'bankAccountTitle': bankAccountTitle,
        'bankAccountNumber': bankAccountNumber,
      };

  factory Settings.fromMap(Map<String, dynamic> m) => Settings(
        commissionPct: (m['commissionPct'] as num?)?.toInt() ?? 20,
        minWalletBalanceBike:
            (m['minWalletBalanceBike'] as num?)?.toInt() ?? 200,
        minWalletBalanceCar: (m['minWalletBalanceCar'] as num?)?.toInt() ??
            (m['minWalletBalance'] as num?)?.toInt() ??
            500,
        requestExpirySec: (m['requestExpirySec'] as num?)?.toInt() ?? 180,
        offerExpirySec: (m['offerExpirySec'] as num?)?.toInt() ?? 60,
        popupCountdownSec: (m['popupCountdownSec'] as num?)?.toInt() ?? 30,
        searchRadiusKm: (m['searchRadiusKm'] as num?)?.toDouble() ?? 3,
        radarRadiusKm: (m['radarRadiusKm'] as num?)?.toDouble() ?? 5,
        womenOnlyWaitSec: (m['womenOnlyWaitSec'] as num?)?.toInt() ?? 60,
        offerFloorPct: (m['offerFloorPct'] as num?)?.toInt() ?? 70,
        minFare: (m['minFare'] as num?)?.toInt() ?? 150,
        surgeEnabled: m['surgeEnabled'] as bool? ?? false,
        surgeMultiplier: (m['surgeMultiplier'] as num?)?.toDouble() ?? 1.0,
        ratingThreshold: (m['ratingThreshold'] as num?)?.toDouble() ?? 3.0,
        minRatingsBeforeSuspension:
            (m['minRatingsBeforeSuspension'] as num?)?.toInt() ?? 10,
        weeklyBonusTarget: (m['weeklyBonusTarget'] as num?)?.toInt() ?? 0,
        weeklyBonusAmount: (m['weeklyBonusAmount'] as num?)?.toInt() ?? 0,
        referralReward: (m['referralReward'] as num?)?.toInt() ?? 500,
        rideHistoryRetentionDays:
            (m['rideHistoryRetentionDays'] as num?)?.toInt() ?? 365,
        supportPhone: m['supportPhone'] as String? ?? '',
        supportWhatsapp: m['supportWhatsapp'] as String? ?? '',
        bankName: m['bankName'] as String? ?? '',
        bankAccountTitle: m['bankAccountTitle'] as String? ?? '',
        bankAccountNumber: m['bankAccountNumber'] as String? ?? '',
      );

  Settings copyWith({
    int? commissionPct,
    int? minWalletBalanceBike,
    int? minWalletBalanceCar,
    int? requestExpirySec,
    int? offerExpirySec,
    int? popupCountdownSec,
    double? searchRadiusKm,
    double? radarRadiusKm,
    int? womenOnlyWaitSec,
    int? offerFloorPct,
    int? minFare,
    bool? surgeEnabled,
    double? surgeMultiplier,
    double? ratingThreshold,
    int? minRatingsBeforeSuspension,
    int? weeklyBonusTarget,
    int? weeklyBonusAmount,
    int? referralReward,
    int? rideHistoryRetentionDays,
    String? supportPhone,
    String? supportWhatsapp,
    String? bankName,
    String? bankAccountTitle,
    String? bankAccountNumber,
  }) =>
      Settings(
        commissionPct: commissionPct ?? this.commissionPct,
        minWalletBalanceBike: minWalletBalanceBike ?? this.minWalletBalanceBike,
        minWalletBalanceCar: minWalletBalanceCar ?? this.minWalletBalanceCar,
        requestExpirySec: requestExpirySec ?? this.requestExpirySec,
        offerExpirySec: offerExpirySec ?? this.offerExpirySec,
        popupCountdownSec: popupCountdownSec ?? this.popupCountdownSec,
        searchRadiusKm: searchRadiusKm ?? this.searchRadiusKm,
        radarRadiusKm: radarRadiusKm ?? this.radarRadiusKm,
        womenOnlyWaitSec: womenOnlyWaitSec ?? this.womenOnlyWaitSec,
        offerFloorPct: offerFloorPct ?? this.offerFloorPct,
        minFare: minFare ?? this.minFare,
        surgeEnabled: surgeEnabled ?? this.surgeEnabled,
        surgeMultiplier: surgeMultiplier ?? this.surgeMultiplier,
        ratingThreshold: ratingThreshold ?? this.ratingThreshold,
        minRatingsBeforeSuspension:
            minRatingsBeforeSuspension ?? this.minRatingsBeforeSuspension,
        weeklyBonusTarget: weeklyBonusTarget ?? this.weeklyBonusTarget,
        weeklyBonusAmount: weeklyBonusAmount ?? this.weeklyBonusAmount,
        referralReward: referralReward ?? this.referralReward,
        rideHistoryRetentionDays:
            rideHistoryRetentionDays ?? this.rideHistoryRetentionDays,
        supportPhone: supportPhone ?? this.supportPhone,
        supportWhatsapp: supportWhatsapp ?? this.supportWhatsapp,
        bankName: bankName ?? this.bankName,
        bankAccountTitle: bankAccountTitle ?? this.bankAccountTitle,
        bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
      );
}
