import 'package:latlong2/latlong.dart';

class UserProfileModel {
  final String uid;
  final String email;
  final String fullName;
  final String phone;
  final String primaryRole;
  final bool active;
  final int? schoolId;
  final int? driverId;
  final int? ownerId;

  UserProfileModel({
    required this.uid,
    required this.email,
    required this.fullName,
    required this.phone,
    required this.primaryRole,
    required this.active,
    this.schoolId,
    this.driverId,
    this.ownerId,
  });

  bool get isStaff => const [
        'mobuss_super_admin',
        'operations_manager',
        'fleet_manager',
        'school_account_manager',
        'finance_officer',
        'safety_support_agent',
      ].contains(primaryRole);

  bool get isSchoolAdmin => primaryRole == 'school_admin' || isStaff;
  bool get isDriver =>
      primaryRole == 'driver' ||
      primaryRole == 'mobuss_super_admin' ||
      primaryRole == 'operations_manager';
  bool get isVehicleOwner => primaryRole == 'vehicle_owner';
  bool get isParentClient =>
      primaryRole == 'parent_guardian' || isVehicleOwner || isStaff;

  String get roleLabel {
    switch (primaryRole) {
      case 'mobuss_super_admin':
        return 'Super Admin MôBus';
      case 'operations_manager':
        return 'Gestor de Operações';
      case 'fleet_manager':
        return 'Gestor de Frota';
      case 'school_account_manager':
        return 'Gestor de Contas Escolares';
      case 'finance_officer':
        return 'Oficial Financeiro';
      case 'safety_support_agent':
        return 'Agente Segurança & SOS';
      case 'school_admin':
        return 'Administrador Escolar';
      case 'driver':
        return 'Motorista Oficial';
      case 'vehicle_owner':
        return 'Proprietário Parceiro';
      default:
        return 'Encarregado de Educação';
    }
  }

  factory UserProfileModel.fromMap(Map<String, dynamic> map) {
    return UserProfileModel(
      uid: (map['uid'] ?? '').toString(),
      email: (map['email'] ?? '').toString(),
      fullName: (map['fullName'] ?? 'Utilizador MôBus').toString(),
      phone: (map['phone'] ?? '').toString(),
      primaryRole: (map['primaryRole'] ?? 'parent_guardian').toString(),
      active: map['active'] != false,
      schoolId: (map['schoolId'] as num?)?.toInt(),
      driverId: (map['driverId'] as num?)?.toInt(),
      ownerId: (map['ownerId'] as num?)?.toInt(),
    );
  }
}

class PricingConfigModel {
  final int studentMonthlyFeeAoa;
  final int driverMonthlyFeeAoa;
  final int ivaPercent;
  final String companyName;
  final String companyNif;
  final String companyAddress;
  final String multicaixaEntityCode;

  const PricingConfigModel({
    this.studentMonthlyFeeAoa = 3000,
    this.driverMonthlyFeeAoa = 33000,
    this.ivaPercent = 14,
    this.companyName = 'MôBus Angola Transporte Escolar Lda.',
    this.companyNif = '5417209418',
    this.companyAddress = 'Av. Comandante Valódia, Luanda, Angola',
    this.multicaixaEntityCode = '00845',
  });

  factory PricingConfigModel.fromMap(Map<String, dynamic> map) {
    return PricingConfigModel(
      studentMonthlyFeeAoa:
          (map['studentMonthlyFeeAoa'] as num?)?.toInt() ?? 3000,
      driverMonthlyFeeAoa:
          (map['driverMonthlyFeeAoa'] as num?)?.toInt() ?? 33000,
      ivaPercent: (map['ivaPercent'] as num?)?.toInt() ?? 14,
      companyName:
          (map['companyName'] ?? 'MôBus Angola Transporte Escolar Lda.')
              .toString(),
      companyNif: (map['companyNif'] ?? '5417209418').toString(),
      companyAddress:
          (map['companyAddress'] ?? 'Av. Comandante Valódia, Luanda, Angola')
              .toString(),
      multicaixaEntityCode:
          (map['multicaixaEntityCode'] ?? '00845').toString(),
    );
  }
}

class NotificationModel {
  final int id;
  final String userUid;
  final String type;
  final String title;
  final String body;
  final int? tripId;
  final int? studentId;
  final String? readAt;
  final String createdAt;

  const NotificationModel({
    required this.id,
    required this.userUid,
    required this.type,
    required this.title,
    required this.body,
    this.tripId,
    this.studentId,
    this.readAt,
    required this.createdAt,
  });

  bool get isUnread => readAt == null || readAt!.isEmpty;

  String get typeLabel {
    switch (type) {
      case 'trip_started':
        return 'Viagem Iniciada';
      case 'geofence_approach':
        return 'Chegada Próxima';
      case 'boarded':
        return 'Embarque';
      case 'handed_over':
        return 'Entrega Confirmada';
      case 'delay':
        return 'Atraso';
      case 'sos':
        return 'Alerta SOS';
      case 'absence':
        return 'Ausência';
      case 'payment':
        return 'Pagamento';
      default:
        return 'Notificação';
    }
  }

  factory NotificationModel.fromMap(Map<String, dynamic> map) {
    return NotificationModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      userUid: (map['userUid'] ?? '').toString(),
      type: (map['type'] ?? 'info').toString(),
      title: (map['title'] ?? '').toString(),
      body: (map['body'] ?? '').toString(),
      tripId: (map['tripId'] as num?)?.toInt(),
      studentId: (map['studentId'] as num?)?.toInt(),
      readAt: map['readAt']?.toString(),
      createdAt: (map['createdAt'] ?? '').toString(),
    );
  }
}

class RouteStopModel {
  final int position;
  final String name;
  final double latitude;
  final double longitude;
  final String scheduledTime;

  RouteStopModel({
    required this.position,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.scheduledTime,
  });

  LatLng get point => LatLng(latitude, longitude);

  factory RouteStopModel.fromMap(Map<String, dynamic> map) {
    return RouteStopModel(
      position: (map['position'] as num?)?.toInt() ?? 0,
      name: (map['name'] ?? '').toString(),
      latitude: (map['latitude'] as num?)?.toDouble() ?? -8.8383,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 13.2344,
      scheduledTime: (map['scheduledTime'] ?? '07:00').toString(),
    );
  }
}

class RouteModel {
  final int id;
  final String code;
  final String name;
  final String corridor;
  final bool active;
  final List<LatLng> path;
  final List<RouteStopModel> stops;

  RouteModel({
    required this.id,
    required this.code,
    required this.name,
    required this.corridor,
    required this.active,
    required this.path,
    required this.stops,
  });

  RouteStopModel? findStop(String stopName) {
    final target = stopName.trim().toLowerCase();
    for (final s in stops) {
      if (s.name.trim().toLowerCase() == target) return s;
    }
    for (final s in stops) {
      if (s.name.toLowerCase().contains(target) ||
          target.contains(s.name.toLowerCase())) {
        return s;
      }
    }
    return stops.isNotEmpty ? stops.first : null;
  }

  factory RouteModel.fromMap(Map<String, dynamic> map) {
    final rawPath = (map['pathCoordinates'] as List?) ?? [];
    final coords = rawPath.map((item) {
      if (item is List && item.length >= 2) {
        return LatLng((item[0] as num).toDouble(), (item[1] as num).toDouble());
      }
      if (item is Map) {
        return LatLng(
          ((item['lat'] ?? item['latitude']) as num).toDouble(),
          ((item['lng'] ?? item['longitude']) as num).toDouble(),
        );
      }
      return const LatLng(-8.8383, 13.2344);
    }).toList();

    final rawStops = (map['stops'] as List?) ?? [];
    final stops = rawStops
        .whereType<Map>()
        .map((s) => RouteStopModel.fromMap(Map<String, dynamic>.from(s)))
        .toList();

    return RouteModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      code: (map['code'] ?? 'ROTA-A').toString(),
      name: (map['name'] ?? 'Rota').toString(),
      corridor: (map['corridor'] ?? '').toString(),
      active: map['active'] != false,
      path: coords,
      stops: stops,
    );
  }
}

class TripModel {
  final int id;
  final String tripCode;
  final String routeCode;
  final String routeName;
  final String legType;
  final int? schoolId;
  final int? vehicleId;
  final int? driverId;
  final String state;
  final double? lastLat;
  final double? lastLng;
  final String? lastLocationAt;
  final String gpsStatus;
  final bool emptyBusSweepVerified;
  final String? delayReason;
  final String? delayNote;
  final String? delayReportedAt;
  final String? driverName;
  final String? driverPhone;
  final String? driverPhotoUrl;
  final String? vehiclePlate;
  final int? fleetNumber;

  TripModel({
    required this.id,
    required this.tripCode,
    required this.routeCode,
    required this.routeName,
    required this.legType,
    this.schoolId,
    this.vehicleId,
    this.driverId,
    required this.state,
    this.lastLat,
    this.lastLng,
    this.lastLocationAt,
    required this.gpsStatus,
    required this.emptyBusSweepVerified,
    this.delayReason,
    this.delayNote,
    this.delayReportedAt,
    this.driverName,
    this.driverPhone,
    this.driverPhotoUrl,
    this.vehiclePlate,
    this.fleetNumber,
  });

  LatLng? get position =>
      (lastLat != null && lastLng != null) ? LatLng(lastLat!, lastLng!) : null;

  bool get isActiveTrip =>
      state != 'completed' && state != 'cancelled';

  bool get isDelayed =>
      isActiveTrip &&
      (state == 'delayed' || (delayReason != null && delayReason!.isNotEmpty));

  bool get isGpsLive {
    if (gpsStatus != 'live' || position == null) return false;
    if (lastLocationAt == null || lastLocationAt!.isEmpty) return true;
    final parsed = DateTime.tryParse(lastLocationAt!);
    if (parsed == null) return true;
    return DateTime.now().toUtc().difference(parsed.toUtc()).inMinutes < 10;
  }

  /// Computes straight-line distance in meters to a target stop.
  double? distanceMetersTo(LatLng target) {
    final pos = position;
    if (pos == null) return null;
    const distance = Distance();
    return distance.as(LengthUnit.Meter, pos, target);
  }

  /// Estimates ETA in minutes assuming ~24 km/h urban Luanda bus speed (14 km/h if delayed).
  int? etaMinutesTo(LatLng target) {
    final meters = distanceMetersTo(target);
    if (meters == null) return null;
    final roadMeters = meters * 1.25;
    final speedMPerMin = isDelayed ? 233.0 : 400.0;
    final mins = (roadMeters / speedMPerMin).ceil();
    return mins < 1 ? 1 : mins;
  }

  String get stateLabel {
    switch (state) {
      case 'scheduled':
        return 'Agendada';
      case 'driver_checked_in':
        return 'Motorista pronto';
      case 'in_progress':
        return 'Em viagem';
      case 'at_stop':
        return 'Na paragem';
      case 'boarding':
        return 'Em embarque';
      case 'at_school':
        return 'Na escola';
      case 'return_in_progress':
        return 'Regresso em curso';
      case 'handover_pending':
        return 'Aguarda entrega';
      case 'completed':
        return 'Concluída';
      case 'delayed':
        return 'Com atraso';
      case 'cancelled':
        return 'Cancelada';
      case 'incident':
        return 'Ocorrência';
      default:
        return state;
    }
  }

  factory TripModel.fromMap(Map<String, dynamic> map) {
    return TripModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      tripCode: (map['tripCode'] ?? '').toString(),
      routeCode: (map['routeCode'] ?? 'ROTA-A').toString(),
      routeName: (map['routeName'] ?? 'Rota Escolar').toString(),
      legType: (map['legType'] ?? 'morning').toString(),
      schoolId: (map['schoolId'] as num?)?.toInt(),
      vehicleId: (map['vehicleId'] as num?)?.toInt(),
      driverId: (map['driverId'] as num?)?.toInt(),
      state: (map['state'] ?? 'scheduled').toString(),
      lastLat: double.tryParse((map['lastLat'] ?? '').toString()),
      lastLng: double.tryParse((map['lastLng'] ?? '').toString()),
      lastLocationAt: map['lastLocationAt']?.toString(),
      gpsStatus: (map['gpsStatus'] ?? 'unavailable').toString(),
      emptyBusSweepVerified: map['emptyBusSweepVerified'] == true,
      delayReason: map['delayReason']?.toString(),
      delayNote: map['delayNote']?.toString(),
      delayReportedAt: map['delayReportedAt']?.toString(),
      driverName: map['driverName']?.toString(),
      driverPhone: map['driverPhone']?.toString(),
      driverPhotoUrl: map['driverPhotoUrl']?.toString(),
      vehiclePlate: map['vehiclePlate']?.toString(),
      fleetNumber: (map['fleetNumber'] as num?)?.toInt(),
    );
  }
}

class StudentModel {
  final int id;
  final String fullName;
  final int schoolId;
  final String schoolName;
  final String routeCode;
  final String stopName;
  final int? stopIndex;
  final String enrollmentStatus;
  final String currentJourneyState;
  final String guardianName;
  final String guardianPhone;
  final String? guardianEmail;
  final String? guardianUid;
  final String? handoverPin;
  final String handoverPinStatus;
  final String? handoverPinRotatedAt;
  final String? photoUrl;
  final String? assignedDriverName;
  final String? assignedDriverPhone;
  final String? assignedDriverPhotoUrl;
  final int? assignedFleetNumber;
  final String? assignedVehiclePlate;
  final String? absentDate;

  StudentModel({
    required this.id,
    required this.fullName,
    required this.schoolId,
    required this.schoolName,
    required this.routeCode,
    required this.stopName,
    this.stopIndex,
    required this.enrollmentStatus,
    required this.currentJourneyState,
    required this.guardianName,
    required this.guardianPhone,
    this.guardianEmail,
    this.guardianUid,
    this.handoverPin,
    required this.handoverPinStatus,
    this.handoverPinRotatedAt,
    this.photoUrl,
    this.assignedDriverName,
    this.assignedDriverPhone,
    this.assignedDriverPhotoUrl,
    this.assignedFleetNumber,
    this.assignedVehiclePlate,
    this.absentDate,
  });

  String get journeyStateLabel {
    switch (currentJourneyState) {
      case 'present':
        return 'Presente';
      case 'boarded':
        return 'A bordo';
      case 'in_transit':
        return 'Em viagem';
      case 'at_destination':
        return 'No destino';
      case 'handover_pending':
        return 'Aguarda entrega';
      case 'handed_over':
        return 'Entregue';
      case 'absent':
        return 'Ausente';
      case 'verification_failed':
        return 'PIN inválido';
      default:
        return 'Aguarda recolha';
    }
  }

  factory StudentModel.fromMap(Map<String, dynamic> map) {
    return StudentModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      fullName: (map['fullName'] ?? 'Aluno').toString(),
      schoolId: (map['schoolId'] as num?)?.toInt() ?? 1,
      schoolName: (map['schoolName'] ?? 'Escola Parceira').toString(),
      routeCode: (map['routeCode'] ?? 'ROTA-A').toString(),
      stopName: (map['stopName'] ?? 'Paragem').toString(),
      stopIndex: (map['stopIndex'] as num?)?.toInt(),
      enrollmentStatus: (map['enrollmentStatus'] ?? 'active').toString(),
      currentJourneyState: (map['currentJourneyState'] ?? 'expected').toString(),
      guardianName: (map['guardianName'] ?? 'Encarregado').toString(),
      guardianPhone: (map['guardianPhone'] ?? '').toString(),
      guardianEmail: map['guardianEmail']?.toString(),
      guardianUid: map['guardianUid']?.toString(),
      handoverPin: map['handoverPin']?.toString(),
      handoverPinStatus: (map['handoverPinStatus'] ?? 'active').toString(),
      handoverPinRotatedAt: map['handoverPinRotatedAt']?.toString(),
      photoUrl: map['photoUrl']?.toString(),
      assignedDriverName: map['assignedDriverName']?.toString(),
      assignedDriverPhone: map['assignedDriverPhone']?.toString(),
      assignedDriverPhotoUrl: map['assignedDriverPhotoUrl']?.toString(),
      assignedFleetNumber: (map['assignedFleetNumber'] as num?)?.toInt(),
      assignedVehiclePlate: map['assignedVehiclePlate']?.toString(),
      absentDate: map['absentDate']?.toString(),
    );
  }
}

class VehicleModel {
  final int id;
  final int fleetNumber;
  final String plate;
  final String ownershipType;
  final int? ownerId;
  final String status;
  final String? routeCode;
  final String? routeName;
  final int capacity;
  final int fuelPercent;
  final String? dnvtExpiry;
  final String dnvtStatus;
  final String? insuranceProvider;
  final String insuranceStatus;
  final int? assignedSchoolId;
  final int? assignedDriverId;

  VehicleModel({
    required this.id,
    required this.fleetNumber,
    required this.plate,
    this.ownershipType = 'mobuss',
    this.ownerId,
    required this.status,
    this.routeCode,
    this.routeName,
    required this.capacity,
    required this.fuelPercent,
    this.dnvtExpiry,
    required this.dnvtStatus,
    this.insuranceProvider,
    required this.insuranceStatus,
    this.assignedSchoolId,
    this.assignedDriverId,
  });

  String get statusLabel {
    switch (status) {
      case 'available':
        return 'Disponível';
      case 'assigned':
        return 'Atribuída';
      case 'on_trip':
        return 'Em viagem';
      case 'reserve':
        return 'Reserva';
      case 'maintenance':
        return 'Manutenção';
      case 'out_of_service':
        return 'Fora de serviço';
      case 'suspended':
        return 'Suspensa';
      default:
        return status;
    }
  }

  factory VehicleModel.fromMap(Map<String, dynamic> map) {
    return VehicleModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      fleetNumber: (map['fleetNumber'] as num?)?.toInt() ?? 0,
      plate: (map['plate'] ?? '').toString(),
      ownershipType: (map['ownershipType'] ?? 'mobuss').toString(),
      ownerId: (map['ownerId'] as num?)?.toInt(),
      status: (map['status'] ?? 'available').toString(),
      routeCode: map['routeCode']?.toString(),
      routeName: map['routeName']?.toString(),
      capacity: (map['capacity'] as num?)?.toInt() ?? 22,
      fuelPercent: (map['fuelPercent'] as num?)?.toInt() ?? 80,
      dnvtExpiry: map['dnvtExpiry']?.toString(),
      dnvtStatus: (map['dnvtStatus'] ?? 'valid').toString(),
      insuranceProvider: map['insuranceProvider']?.toString(),
      insuranceStatus: (map['insuranceStatus'] ?? 'valid').toString(),
      assignedSchoolId: (map['assignedSchoolId'] as num?)?.toInt(),
      assignedDriverId: (map['assignedDriverId'] as num?)?.toInt(),
    );
  }
}

class DriverModel {
  final int id;
  final String fullName;
  final String phone;
  final String licenceCategory;
  final String licenceNumber;
  final String? licenceExpiry;
  final String verificationStatus;
  final String availabilityStatus;
  final int? employerSchoolId;
  final String? email;
  final bool loginActive;
  final String? photoUrl;

  DriverModel({
    required this.id,
    required this.fullName,
    required this.phone,
    this.licenceCategory = 'Pesados Profissional D',
    required this.licenceNumber,
    this.licenceExpiry,
    required this.verificationStatus,
    required this.availabilityStatus,
    this.employerSchoolId,
    this.email,
    this.loginActive = false,
    this.photoUrl,
  });

  String get availabilityLabel {
    switch (availabilityStatus) {
      case 'in_service':
        return 'Em serviço';
      case 'available':
        return 'Disponível';
      case 'off_duty':
        return 'Fora de turno';
      default:
        return availabilityStatus;
    }
  }

  String get verificationLabel {
    switch (verificationStatus) {
      case 'verified':
        return 'Verificado';
      case 'suspended':
        return 'Suspenso';
      default:
        return 'Pendente';
    }
  }

  factory DriverModel.fromMap(Map<String, dynamic> map) {
    return DriverModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      fullName: (map['fullName'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      licenceCategory:
          (map['licenceCategory'] ?? 'Pesados Profissional D').toString(),
      licenceNumber: (map['licenceNumber'] ?? '').toString(),
      licenceExpiry: map['licenceExpiry']?.toString(),
      verificationStatus: (map['verificationStatus'] ?? 'verified').toString(),
      availabilityStatus: (map['availabilityStatus'] ?? 'available').toString(),
      employerSchoolId: (map['employerSchoolId'] as num?)?.toInt(),
      email: map['email']?.toString(),
      loginActive: map['loginActive'] == true,
      photoUrl: map['photoUrl']?.toString(),
    );
  }
}

class IncidentModel {
  final int id;
  final String category;
  final String severity;
  final String description;
  final String status;
  final String reporterName;
  final String? routeCode;
  final String createdAt;

  IncidentModel({
    required this.id,
    required this.category,
    required this.severity,
    required this.description,
    required this.status,
    required this.reporterName,
    this.routeCode,
    required this.createdAt,
  });

  factory IncidentModel.fromMap(Map<String, dynamic> map) {
    return IncidentModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      category: (map['category'] ?? 'general_sos').toString(),
      severity: (map['severity'] ?? 'medium').toString(),
      description: (map['description'] ?? '').toString(),
      status: (map['status'] ?? 'new').toString(),
      reporterName: (map['reporterName'] ?? '').toString(),
      routeCode: map['routeCode']?.toString(),
      createdAt: (map['createdAt'] ?? '').toString(),
    );
  }
}

class InvoiceModel {
  final int id;
  final String invoiceNumber;
  final String studentName;
  final String guardianName;
  final int amountAoa;
  final int ivaPercent;
  final String status;
  final String? paymentEntity;
  final String? paymentReferencePin;
  final String createdAt;

  InvoiceModel({
    required this.id,
    required this.invoiceNumber,
    required this.studentName,
    required this.guardianName,
    required this.amountAoa,
    this.ivaPercent = 14,
    required this.status,
    this.paymentEntity,
    this.paymentReferencePin,
    required this.createdAt,
  });

  bool get isConfirmed => status == 'confirmed';

  factory InvoiceModel.fromMap(Map<String, dynamic> map) {
    return InvoiceModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      invoiceNumber: (map['invoiceNumber'] ?? '').toString(),
      studentName: (map['studentName'] ?? '').toString(),
      guardianName: (map['guardianName'] ?? '').toString(),
      amountAoa: (map['amountAoa'] as num?)?.toInt() ?? 0,
      ivaPercent: (map['ivaPercent'] as num?)?.toInt() ?? 14,
      status: (map['status'] ?? 'pending_provider').toString(),
      paymentEntity: map['paymentEntity']?.toString(),
      paymentReferencePin: map['paymentReferencePin']?.toString(),
      createdAt: (map['createdAt'] ?? '').toString(),
    );
  }
}

class SchoolModel {
  final int id;
  final String name;
  final String municipality;
  final String? province;
  final String? address;
  final String? contactName;
  final String? contactPhone;
  final String? contactEmail;
  final String status;

  const SchoolModel({
    required this.id,
    required this.name,
    required this.municipality,
    this.province,
    this.address,
    this.contactName,
    this.contactPhone,
    this.contactEmail,
    this.status = 'active',
  });

  factory SchoolModel.fromMap(Map<String, dynamic> map) {
    return SchoolModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      name: (map['name'] ?? 'Escola Parceira').toString(),
      municipality: (map['municipality'] ?? 'Luanda').toString(),
      province: map['province']?.toString(),
      address: map['address']?.toString(),
      contactName: map['contactName']?.toString(),
      contactPhone: map['contactPhone']?.toString(),
      contactEmail: map['contactEmail']?.toString(),
      status: (map['status'] ?? 'active').toString(),
    );
  }
}

class RouteScheduleModel {
  final int id;
  final int schoolId;
  final int? vehicleId;
  final int? driverId;
  final String routeCode;
  final String routeName;
  final String daysOfWeek;
  final String shiftType;
  final String departureTime;
  final String arrivalTime;
  final bool active;
  final String? notes;

  const RouteScheduleModel({
    required this.id,
    required this.schoolId,
    this.vehicleId,
    this.driverId,
    required this.routeCode,
    required this.routeName,
    required this.daysOfWeek,
    required this.shiftType,
    required this.departureTime,
    required this.arrivalTime,
    this.active = true,
    this.notes,
  });

  String get shiftLabel => shiftType == 'afternoon' ? 'Tarde' : 'Manhã';

  String get daysLabel {
    const map = {
      'mon': 'Seg',
      'tue': 'Ter',
      'wed': 'Qua',
      'thu': 'Qui',
      'fri': 'Sex',
      'sat': 'Sáb',
      'sun': 'Dom',
    };
    final parts = daysOfWeek
        .split(',')
        .map((d) => d.trim().toLowerCase())
        .where((d) => d.isNotEmpty)
        .map((d) => map[d] ?? d.toUpperCase())
        .toList();
    return parts.isEmpty ? 'Seg–Sex' : parts.join(', ');
  }

  factory RouteScheduleModel.fromMap(Map<String, dynamic> map) {
    final rawDays = map['daysOfWeek'];
    final daysStr = rawDays is List
        ? rawDays.map((e) => e.toString()).join(',')
        : (rawDays ?? 'mon,tue,wed,thu,fri').toString();
    return RouteScheduleModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      schoolId: (map['schoolId'] as num?)?.toInt() ?? 1,
      vehicleId: (map['vehicleId'] as num?)?.toInt(),
      driverId: (map['driverId'] as num?)?.toInt(),
      routeCode: (map['routeCode'] ?? 'ROTA-A').toString(),
      routeName: (map['routeName'] ?? map['routeCode'] ?? 'Rota').toString(),
      daysOfWeek: daysStr,
      shiftType: (map['shiftType'] ?? 'morning').toString(),
      departureTime: (map['departureTime'] ?? '06:30').toString(),
      arrivalTime: (map['arrivalTime'] ?? '07:30').toString(),
      active: map['active'] != false,
      notes: map['notes']?.toString(),
    );
  }
}

class TransportChangeRequestModel {
  final int id;
  final int schoolId;
  final String requestedByName;
  final String requestType;
  final String title;
  final String details;
  final String status;
  final String? reviewNotes;
  final String createdAt;

  const TransportChangeRequestModel({
    required this.id,
    required this.schoolId,
    required this.requestedByName,
    required this.requestType,
    required this.title,
    required this.details,
    required this.status,
    this.reviewNotes,
    required this.createdAt,
  });

  String get typeLabel {
    switch (requestType) {
      case 'new_student':
        return 'Novo Aluno';
      case 'stop_change':
        return 'Mudança de Paragem';
      case 'extra_bus':
        return 'Autocarro Extra';
      case 'schedule_change':
        return 'Ajuste de Horário';
      case 'remove_student':
        return 'Cancelamento de Aluno';
      default:
        return requestType;
    }
  }

  String get statusLabel {
    switch (status) {
      case 'approved':
        return 'Aprovado';
      case 'rejected':
        return 'Recusado';
      case 'under_review':
        return 'Em análise';
      default:
        return 'Pendente';
    }
  }

  factory TransportChangeRequestModel.fromMap(Map<String, dynamic> map) {
    return TransportChangeRequestModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      schoolId: (map['schoolId'] as num?)?.toInt() ?? 1,
      requestedByName: (map['requestedByName'] ?? 'Secretaria Escolar').toString(),
      requestType: (map['requestType'] ?? 'new_student').toString(),
      title: (map['title'] ?? '').toString(),
      details: (map['details'] ?? '').toString(),
      status: (map['status'] ?? 'pending').toString(),
      reviewNotes: map['reviewNotes']?.toString(),
      createdAt: (map['createdAt'] ?? '').toString(),
    );
  }
}

class RouteMessageModel {
  final int id;
  final String routeCode;
  final int? tripId;
  final int? schoolId;
  final String senderUid;
  final String senderName;
  final String senderRole;
  final bool fromDriver;
  final String text;
  final String createdAt;

  const RouteMessageModel({
    required this.id,
    required this.routeCode,
    this.tripId,
    this.schoolId,
    required this.senderUid,
    required this.senderName,
    required this.senderRole,
    required this.fromDriver,
    required this.text,
    required this.createdAt,
  });

  String get timeLabel {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  factory RouteMessageModel.fromMap(Map<String, dynamic> map) {
    return RouteMessageModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      routeCode: (map['routeCode'] ?? 'ROTA-A').toString(),
      tripId: (map['tripId'] as num?)?.toInt(),
      schoolId: (map['schoolId'] as num?)?.toInt(),
      senderUid: (map['senderUid'] ?? '').toString(),
      senderName: (map['senderName'] ?? 'Utilizador').toString(),
      senderRole: (map['senderRole'] ?? 'parent_guardian').toString(),
      fromDriver: map['fromDriver'] == true,
      text: (map['text'] ?? '').toString(),
      createdAt: (map['createdAt'] ?? '').toString(),
    );
  }
}

class RoadHazardModel {
  final int id;
  final String routeCode;
  final int? tripId;
  final int? schoolId;
  final String label;
  final String reportedByUid;
  final String reportedByName;
  final double? latitude;
  final double? longitude;
  final bool active;
  final String createdAt;
  final String? clearedAt;

  const RoadHazardModel({
    required this.id,
    required this.routeCode,
    this.tripId,
    this.schoolId,
    required this.label,
    required this.reportedByUid,
    required this.reportedByName,
    this.latitude,
    this.longitude,
    required this.active,
    required this.createdAt,
    this.clearedAt,
  });

  factory RoadHazardModel.fromMap(Map<String, dynamic> map) {
    return RoadHazardModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      routeCode: (map['routeCode'] ?? 'ROTA-A').toString(),
      tripId: (map['tripId'] as num?)?.toInt(),
      schoolId: (map['schoolId'] as num?)?.toInt(),
      label: (map['label'] ?? 'Engarrafamento').toString(),
      reportedByUid: (map['reportedByUid'] ?? '').toString(),
      reportedByName: (map['reportedByName'] ?? 'Motorista').toString(),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      active: map['active'] == true,
      createdAt: (map['createdAt'] ?? '').toString(),
      clearedAt: map['clearedAt']?.toString(),
    );
  }
}

class FuelLogModel {
  final int id;
  final int? vehicleId;
  final int? fleetNumber;
  final String routeCode;
  final int? schoolId;
  final double liters;
  final String? station;
  final String loggedByUid;
  final String loggedByName;
  final String? notes;
  final String createdAt;

  const FuelLogModel({
    required this.id,
    this.vehicleId,
    this.fleetNumber,
    required this.routeCode,
    this.schoolId,
    required this.liters,
    this.station,
    required this.loggedByUid,
    required this.loggedByName,
    this.notes,
    required this.createdAt,
  });

  factory FuelLogModel.fromMap(Map<String, dynamic> map) {
    return FuelLogModel(
      id: (map['id'] as num?)?.toInt() ?? 0,
      vehicleId: (map['vehicleId'] as num?)?.toInt(),
      fleetNumber: (map['fleetNumber'] as num?)?.toInt(),
      routeCode: (map['routeCode'] ?? 'ROTA-A').toString(),
      schoolId: (map['schoolId'] as num?)?.toInt(),
      liters: (map['liters'] as num?)?.toDouble() ?? 0,
      station: map['station']?.toString(),
      loggedByUid: (map['loggedByUid'] ?? '').toString(),
      loggedByName: (map['loggedByName'] ?? 'Motorista').toString(),
      notes: map['notes']?.toString(),
      createdAt: (map['createdAt'] ?? '').toString(),
    );
  }
}

