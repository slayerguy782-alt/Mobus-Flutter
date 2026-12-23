import { doc, getDoc, writeBatch } from 'firebase/firestore';
import { db, handleFirestoreError, OperationType } from './firebase';
import { LUANDA_ROUTES, pointAtRoute } from './route-luanda';

const SEED_SENTINEL = doc(db, 'meta', 'seed_v1');

export async function ensureFirestoreSeeded(actorUid: string, actorEmail: string | null): Promise<boolean> {
  try {
    const snap = await getDoc(SEED_SENTINEL);
    if (snap.exists() && snap.data()?.seeded === true) {
      return false;
    }
  } catch {
    // Non-admin users cannot create seed sentinel; fail quietly
    return false;
  }

  const nowIso = new Date().toISOString();
  const todayStr = nowIso.slice(0, 10);
  const batch = writeBatch(db);

  // 1. Pricing Config
  batch.set(doc(db, 'pricing_configs', 'default'), {
    studentMonthlyFeeAoa: 3000,
    driverMonthlyFeeAoa: 33000,
    schoolBusSingleShiftAoa: 33000,
    schoolBusDoubleShiftAoa: 33000,
    ivaPercent: 14,
    companyName: 'MôBus Angola Transporte Escolar Lda.',
    companyNif: '5417209418',
    companyAddress: 'Av. Comandante Valódia, Luanda, Angola',
    multicaixaEntityCode: '00845',
    fiscalIntegrationStatus: 'sandbox_pending_agt_certification',
    updatedByUid: actorUid,
    updatedAt: nowIso,
  });

  // 2. Schools
  const schoolsSeed = [
    {
      id: 1,
      name: 'Escola Primária do Morro Bento',
      municipality: 'Talatona',
      province: 'Luanda',
      nif: '5401928311',
      address: 'Bairro Morro Bento, Luanda',
      contactName: 'Dra. Carla Mendes',
      contactPhone: '+244 923 111 222',
      contactEmail: 'direcao@morrobento.edu.ao',
      operatingCalendar: 'Seg–Sex · 06:30–18:00',
      status: 'active',
      createdAt: nowIso,
    },
    {
      id: 2,
      name: 'Colégio São Paulo (Maianga)',
      municipality: 'Luanda',
      province: 'Luanda',
      nif: '5402847192',
      address: 'Rua Rei Katyavala, Maianga',
      contactName: 'Prof. Manuel Sousa',
      contactPhone: '+244 912 444 555',
      contactEmail: 'secretaria@colegiosaopaulo.ao',
      operatingCalendar: 'Seg–Sex · 06:30–17:30',
      status: 'active',
      createdAt: nowIso,
    },
    {
      id: 3,
      name: 'Complexo Escolar do Kilamba',
      municipality: 'Belas',
      province: 'Luanda',
      nif: '5403918274',
      address: 'Centralidade do Kilamba, Quarteirão F',
      contactName: 'Dra. Sofia Neto',
      contactPhone: '+244 934 777 888',
      contactEmail: 'adm@complexokilamba.ao',
      operatingCalendar: 'Seg–Sex · 06:45–18:00',
      status: 'active',
      createdAt: nowIso,
    },
  ];
  for (const s of schoolsSeed) {
    batch.set(doc(db, 'schools', String(s.id)), s);
  }

  // 3. Contracts
  const contractsSeed = [
    {
      id: 1,
      contractNumber: 'MB-2026-001',
      schoolId: 1,
      schoolName: 'Escola Primária do Morro Bento',
      payerModel: 'school',
      pinPolicy: 'both',
      busesAllocated: 2,
      studentsCovered: 44,
      monthlyValueAoa: 198000,
      shiftRegime: 'both',
      serviceModel: 'software',
      status: 'active',
      startDate: '2026-09-01',
      endDate: '2027-07-31',
      createdAt: nowIso,
    },
    {
      id: 2,
      contractNumber: 'MB-2026-002',
      schoolId: 2,
      schoolName: 'Colégio São Paulo (Maianga)',
      payerModel: 'mixed',
      pinPolicy: 'both',
      busesAllocated: 1,
      studentsCovered: 22,
      monthlyValueAoa: 99000,
      shiftRegime: 'both',
      serviceModel: 'full_service',
      status: 'active',
      startDate: '2026-09-01',
      endDate: '2027-07-31',
      createdAt: nowIso,
    },
    {
      id: 3,
      contractNumber: 'MB-2026-003',
      schoolId: 3,
      schoolName: 'Complexo Escolar do Kilamba',
      payerModel: 'parent',
      pinPolicy: 'dropoff',
      busesAllocated: 2,
      studentsCovered: 40,
      monthlyValueAoa: 186000,
      shiftRegime: 'both',
      serviceModel: 'software',
      status: 'active',
      startDate: '2026-09-01',
      endDate: '2027-07-31',
      createdAt: nowIso,
    },
  ];
  for (const c of contractsSeed) {
    batch.set(doc(db, 'contracts', String(c.id)), c);
  }

  // 4. Vehicle Owners
  const ownersSeed = [
    {
      id: 1,
      fullName: 'MôBus Frota Própria Lda.',
      ownerType: 'mobuss',
      nif: '5417209418',
      phone: '+244 923 000 001',
      email: 'frota@mobuss.ao',
      settlementModel: 'monthly_fixed',
      monthlySettlementAoa: 0,
      verificationStatus: 'verified',
      createdAt: nowIso,
    },
    {
      id: 2,
      fullName: 'António Kiala (Parceiro)',
      ownerType: 'independent',
      nif: '004928172LA041',
      phone: '+244 924 222 333',
      email: 'antonio.kiala@parceiro.ao',
      settlementModel: 'monthly_fixed',
      monthlySettlementAoa: 240000,
      verificationStatus: 'verified',
      createdAt: nowIso,
    },
  ];
  for (const o of ownersSeed) {
    batch.set(doc(db, 'vehicle_owners', String(o.id)), o);
  }

  // 5. Drivers
  const driversSeed = [
    {
      id: 1,
      fullName: 'João Mateus',
      phone: '+244 923 456 789',
      licenceCategory: 'Pesados Profissional D',
      licenceNumber: 'LD-48291-D',
      licenceExpiry: '2028-05-15',
      employerType: 'school',
      employerSchoolId: 1,
      engagementType: 'employed',
      verificationStatus: 'verified',
      availabilityStatus: 'in_service',
      ratingAvg: '4.9',
      tripsCompleted: 312,
      monthlyCompensationAoa: 33000,
      lastCheckInTime: '06:22',
      createdAt: nowIso,
    },
    {
      id: 2,
      fullName: 'Paulo Cassoma',
      phone: '+244 912 345 678',
      licenceCategory: 'Pesados Profissional D',
      licenceNumber: 'LD-59102-D',
      licenceExpiry: '2027-09-30',
      employerType: 'school',
      employerSchoolId: 2,
      engagementType: 'employed',
      verificationStatus: 'verified',
      availabilityStatus: 'in_service',
      ratingAvg: '4.8',
      tripsCompleted: 204,
      monthlyCompensationAoa: 33000,
      lastCheckInTime: '06:35',
      createdAt: nowIso,
    },
    {
      id: 3,
      fullName: 'Adão Bento',
      phone: '+244 934 567 890',
      licenceCategory: 'Pesados Profissional D',
      licenceNumber: 'LD-31084-D',
      licenceExpiry: '2027-01-20',
      employerType: 'school',
      employerSchoolId: 3,
      engagementType: 'employed',
      verificationStatus: 'verified',
      availabilityStatus: 'available',
      ratingAvg: '4.7',
      tripsCompleted: 148,
      monthlyCompensationAoa: 33000,
      lastCheckInTime: '06:40',
      createdAt: nowIso,
    },
    {
      id: 4,
      fullName: 'Teresa Lunda',
      phone: '+244 945 678 901',
      licenceCategory: 'Pesados Profissional D',
      licenceNumber: 'LD-77412-D',
      licenceExpiry: '2029-03-10',
      employerType: 'mobuss',
      employerSchoolId: 1,
      engagementType: 'contractor',
      verificationStatus: 'verified',
      availabilityStatus: 'available',
      ratingAvg: '5.0',
      tripsCompleted: 185,
      monthlyCompensationAoa: 33000,
      lastCheckInTime: null,
      createdAt: nowIso,
    },
  ];
  for (const d of driversSeed) {
    batch.set(doc(db, 'drivers', String(d.id)), d);
  }

  // 6. Vehicles
  const vehiclesSeed = [
    {
      id: 1,
      fleetNumber: 12,
      plate: 'LD-24-61-AB',
      ownershipType: 'school_owned',
      ownerId: 1,
      assignedDriverId: 1,
      assignedSchoolId: 1,
      routeCode: 'ROTA-A',
      routeName: 'Rota A · Morro Bento',
      capacity: 22,
      status: 'on_trip',
      fuelPercent: 78,
      dnvtExpiry: '2027-08-20',
      dnvtStatus: 'valid',
      insuranceProvider: 'ENSA Seguros de Angola',
      insuranceStatus: 'valid',
      verificationStatus: 'verified',
      createdAt: nowIso,
    },
    {
      id: 2,
      fleetNumber: 7,
      plate: 'LD-31-02-CK',
      ownershipType: 'school_owned',
      ownerId: 2,
      assignedDriverId: 2,
      assignedSchoolId: 2,
      routeCode: 'ROTA-B',
      routeName: 'Rota B · Talatona Express',
      capacity: 24,
      status: 'on_trip',
      fuelPercent: 65,
      dnvtExpiry: '2027-01-12',
      dnvtStatus: 'expiring_soon',
      insuranceProvider: 'Nossa Seguros',
      insuranceStatus: 'valid',
      verificationStatus: 'verified',
      createdAt: nowIso,
    },
    {
      id: 3,
      fleetNumber: 9,
      plate: 'LD-05-49-HM',
      ownershipType: 'partner_owned',
      ownerId: 2,
      assignedDriverId: 3,
      assignedSchoolId: 3,
      routeCode: 'ROTA-C',
      routeName: 'Rota C · Viana Sul',
      capacity: 20,
      status: 'assigned',
      fuelPercent: 84,
      dnvtExpiry: '2027-11-05',
      dnvtStatus: 'valid',
      insuranceProvider: 'ENSA Seguros de Angola',
      insuranceStatus: 'valid',
      verificationStatus: 'verified',
      createdAt: nowIso,
    },
    {
      id: 4,
      fleetNumber: 4,
      plate: 'LD-22-88-PL',
      ownershipType: 'mobuss_owned',
      ownerId: 1,
      assignedDriverId: 4,
      assignedSchoolId: 1,
      routeCode: 'ROTA-D',
      routeName: 'Rota D · Baixa & Miramar',
      capacity: 22,
      status: 'available',
      fuelPercent: 92,
      dnvtExpiry: '2028-02-28',
      dnvtStatus: 'valid',
      insuranceProvider: 'ENSA Seguros de Angola',
      insuranceStatus: 'valid',
      verificationStatus: 'verified',
      createdAt: nowIso,
    },
  ];
  for (const v of vehiclesSeed) {
    batch.set(doc(db, 'vehicles', String(v.id)), v);
  }

  // 7. Routes
  const routeEntries = Object.values(LUANDA_ROUTES);
  routeEntries.forEach((cfg, idx) => {
    const routeId = idx + 1;
    const schoolId = idx === 0 ? 1 : idx === 1 ? 2 : idx === 2 ? 3 : 1;
    batch.set(doc(db, 'routes', String(routeId)), {
      id: routeId,
      code: cfg.code,
      name: cfg.name,
      corridor: cfg.corridor,
      schoolId,
      schoolName: cfg.school,
      active: true,
      pathCoordinates: cfg.path.map(([lat, lng]) => ({
        lat: Number(lat.toFixed(6)),
        lng: Number(lng.toFixed(6)),
      })),
      stops: cfg.stops.map((st, sIdx) => {
        const [lat, lng] = pointAtRoute(cfg.path, st.at);
        const totalMins = 6 * 60 + 30 + st.etaMinutes;
        const hh = String(Math.floor(totalMins / 60) % 24).padStart(2, '0');
        const mm = String(totalMins % 60).padStart(2, '0');
        return {
          id: routeId * 100 + sIdx,
          routeId,
          position: sIdx,
          name: st.name,
          latitude: Number(lat.toFixed(6)),
          longitude: Number(lng.toFixed(6)),
          scheduledTime: `${hh}:${mm}`,
          geofenceRadiusM: 500,
        };
      }),
      createdAt: nowIso,
      updatedAt: nowIso,
    });
  });

  // 8. Students (linked to current user as guardian so parent view works immediately!)
  const studentsSeed = [
    {
      id: 1,
      fullName: 'Ana Beatriz Silva',
      schoolId: 1,
      schoolName: 'Escola Primária do Morro Bento',
      contractId: 1,
      routeCode: 'ROTA-A',
      stopName: 'Largo do Kinaxixi',
      stopIndex: 1,
      shift: 'both',
      enrollmentStatus: 'active',
      currentJourneyState: 'boarded',
      pinPolicy: 'both',
      guardianUid: actorUid,
      guardianName: 'Maria Silva',
      guardianPhone: '+244 923 555 111',
      guardianEmail: actorEmail ?? 'familia@mobuss.ao',
      handoverPin: '4829',
      handoverPinStatus: 'active',
      handoverPinMasked: '••••',
      handoverPinRotatedAt: nowIso,
      createdAt: nowIso,
    },
    {
      id: 2,
      fullName: 'Lucas Miguel Silva',
      schoolId: 1,
      schoolName: 'Escola Primária do Morro Bento',
      contractId: 1,
      routeCode: 'ROTA-A',
      stopName: 'Alvalade',
      stopIndex: 3,
      shift: 'both',
      enrollmentStatus: 'active',
      currentJourneyState: 'expected',
      pinPolicy: 'both',
      guardianUid: actorUid,
      guardianName: 'Maria Silva',
      guardianPhone: '+244 923 555 111',
      guardianEmail: actorEmail ?? 'familia@mobuss.ao',
      handoverPin: '7314',
      handoverPinStatus: 'active',
      handoverPinMasked: '••••',
      handoverPinRotatedAt: nowIso,
      createdAt: nowIso,
    },
    {
      id: 3,
      fullName: 'Daniela Tavares',
      schoolId: 2,
      schoolName: 'Colégio São Paulo (Maianga)',
      contractId: 2,
      routeCode: 'ROTA-B',
      stopName: 'Belas Shopping',
      stopIndex: 2,
      shift: 'morning',
      enrollmentStatus: 'active',
      currentJourneyState: 'in_transit',
      pinPolicy: 'both',
      guardianUid: 'demo-guardian-2',
      guardianName: 'Pedro Tavares',
      guardianPhone: '+244 912 666 222',
      guardianEmail: 'pedro.tavares@exemplo.ao',
      handoverPin: '5921',
      handoverPinStatus: 'active',
      handoverPinMasked: '••••',
      handoverPinRotatedAt: nowIso,
      createdAt: nowIso,
    },
    {
      id: 4,
      fullName: 'Tiago Cassule',
      schoolId: 3,
      schoolName: 'Complexo Escolar do Kilamba',
      contractId: 3,
      routeCode: 'ROTA-C',
      stopName: 'Vila de Viana',
      stopIndex: 1,
      shift: 'both',
      enrollmentStatus: 'active',
      currentJourneyState: 'expected',
      pinPolicy: 'dropoff',
      guardianUid: 'demo-guardian-3',
      guardianName: 'Sandra Cassule',
      guardianPhone: '+244 934 111 999',
      guardianEmail: 'sandra.cassule@exemplo.ao',
      handoverPin: '2640',
      handoverPinStatus: 'active',
      handoverPinMasked: '••••',
      handoverPinRotatedAt: nowIso,
      createdAt: nowIso,
    },
  ];
  for (const st of studentsSeed) {
    batch.set(doc(db, 'students', String(st.id)), st);
  }

  // 9. Trips
  const posA = pointAtRoute(LUANDA_ROUTES.route_a.path, 0.35);
  const posB = pointAtRoute(LUANDA_ROUTES.route_b.path, 0.45);
  const tripsSeed = [
    {
      id: 1,
      tripCode: `TRIP-A-${todayStr}`,
      routeCode: 'ROTA-A',
      routeName: 'Rota A · Morro Bento',
      legType: 'morning',
      serviceDate: todayStr,
      schoolId: 1,
      vehicleId: 1,
      driverId: 1,
      state: 'in_progress',
      lastLat: String(posA[0].toFixed(6)),
      lastLng: String(posA[1].toFixed(6)),
      lastLocationAt: nowIso,
      gpsStatus: 'live',
      emptyBusSweepVerified: false,
      progressT: 0.35,
      createdAt: nowIso,
      updatedAt: nowIso,
    },
    {
      id: 2,
      tripCode: `TRIP-B-${todayStr}`,
      routeCode: 'ROTA-B',
      routeName: 'Rota B · Talatona Express',
      legType: 'morning',
      serviceDate: todayStr,
      schoolId: 2,
      vehicleId: 2,
      driverId: 2,
      state: 'boarding',
      lastLat: String(posB[0].toFixed(6)),
      lastLng: String(posB[1].toFixed(6)),
      lastLocationAt: nowIso,
      gpsStatus: 'live',
      emptyBusSweepVerified: false,
      progressT: 0.45,
      createdAt: nowIso,
      updatedAt: nowIso,
    },
    {
      id: 3,
      tripCode: `TRIP-C-${todayStr}`,
      routeCode: 'ROTA-C',
      routeName: 'Rota C · Viana Sul',
      legType: 'morning',
      serviceDate: todayStr,
      schoolId: 3,
      vehicleId: 3,
      driverId: 3,
      state: 'scheduled',
      gpsStatus: 'unavailable',
      emptyBusSweepVerified: false,
      progressT: 0,
      createdAt: nowIso,
      updatedAt: nowIso,
    },
  ];
  for (const t of tripsSeed) {
    batch.set(doc(db, 'trips', String(t.id)), t);
  }

  // 10. Recurring Route Schedules
  batch.set(doc(db, 'route_schedules', '1'), {
    id: 1,
    schoolId: 1,
    vehicleId: 1,
    driverId: 1,
    routeCode: 'ROTA-A',
    routeName: 'Rota A · Morro Bento (Ida)',
    daysOfWeek: 'mon,tue,wed,thu,fri',
    shiftType: 'morning',
    departureTime: '06:30',
    arrivalTime: '07:30',
    active: true,
    notes: 'Recolha corredor Mutamba–Kinaxixi–Morro Bento.',
    createdByUid: actorUid,
    createdAt: nowIso,
    updatedAt: nowIso,
  });
  batch.set(doc(db, 'route_schedules', '2'), {
    id: 2,
    schoolId: 1,
    vehicleId: 1,
    driverId: 1,
    routeCode: 'ROTA-A',
    routeName: 'Rota A · Morro Bento (Regresso)',
    daysOfWeek: 'mon,tue,wed,thu,fri',
    shiftType: 'afternoon',
    departureTime: '12:45',
    arrivalTime: '13:45',
    active: true,
    notes: 'Regresso com validação obrigatória por PIN.',
    createdByUid: actorUid,
    createdAt: nowIso,
    updatedAt: nowIso,
  });

  // 11. Invoices
  batch.set(doc(db, 'invoices', '1'), {
    id: 1,
    invoiceNumber: 'FT-MB-2026-0001',
    schoolId: 1,
    guardianUid: actorUid,
    studentId: 1,
    studentName: 'Ana Beatriz Silva',
    guardianName: 'Maria Silva',
    payerType: 'guardian',
    phone: '+244 923 555 111',
    description: 'Transporte escolar – mês corrente',
    amountAoa: 3000,
    ivaPercent: 14,
    paymentMethod: 'multicaixa_express_entity',
    paymentEntity: '00845',
    paymentReferencePin: '842 193 001',
    status: 'confirmed',
    providerReference: 'MCX-2026-8421',
    fiscalStatus: 'proforma_unverified',
    createdAt: nowIso,
    confirmedAt: nowIso,
  });
  batch.set(doc(db, 'invoices', '2'), {
    id: 2,
    invoiceNumber: 'FT-MB-2026-0002',
    schoolId: 1,
    guardianUid: actorUid,
    studentId: 2,
    studentName: 'Lucas Miguel Silva',
    guardianName: 'Maria Silva',
    payerType: 'guardian',
    phone: '+244 923 555 111',
    description: 'Transporte escolar – mês corrente',
    amountAoa: 3000,
    ivaPercent: 14,
    paymentMethod: 'multicaixa_express_entity',
    paymentEntity: '00845',
    paymentReferencePin: '842 193 002',
    status: 'pending_provider',
    fiscalStatus: 'proforma_unverified',
    createdAt: nowIso,
  });

  // 12. Incidents & Audit Log & Notification
  batch.set(doc(db, 'incidents', '1'), {
    id: 1,
    tripId: 1,
    schoolId: 1,
    busNumber: 12,
    routeCode: 'ROTA-A',
    category: 'traffic_delay',
    severity: 'medium',
    description: 'Trânsito intenso no cruzamento da Maianga — atraso estimado de 8 min.',
    reporterName: 'João Mateus',
    reporterRole: 'driver',
    reporterUid: actorUid,
    driverId: 1,
    driverName: 'João Mateus',
    reason: 'trânsito intenso',
    status: 'acknowledged',
    createdAt: nowIso,
    updatedAt: nowIso,
  });

  batch.set(doc(db, 'notifications', '1'), {
    id: 1,
    userUid: actorUid,
    type: 'boarded',
    title: 'Embarque confirmado',
    body: 'Ana Beatriz Silva embarcou no Autocarro #12 (Rota A) no Largo do Kinaxixi.',
    tripId: 1,
    studentId: 1,
    deliveryStatus: 'in_app_only',
    createdAt: nowIso,
  });

  batch.set(doc(db, 'audit_logs', '1'), {
    id: 1,
    actorUid,
    actorEmail,
    actorRole: 'mobuss_super_admin',
    action: 'system.seed_staging',
    targetEntity: 'firestore',
    targetId: 'seed_v1',
    summary: 'Base de dados Firebase Firestore inicializada com dados de Luanda.',
    createdAt: nowIso,
  });

  batch.set(SEED_SENTINEL, {
    seeded: true,
    seededAt: nowIso,
    seededByUid: actorUid,
  });

  try {
    await batch.commit();
    return true;
  } catch (error) {
    handleFirestoreError(error, OperationType.WRITE, 'meta/seed_v1');
  }
}
