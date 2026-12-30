import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  limit,
  orderBy,
  query,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';
import { getApps, initializeApp } from 'firebase/app';
import { createUserWithEmailAndPassword, getAuth, signOut as fbSignOut } from 'firebase/auth';
import firebaseConfig from '../../firebase-applet-config.json';
import { db, handleFirestoreError, OperationType } from './firebase';
import { ensureFirestoreSeeded } from './firestore-seed';
import { emitTelemetryEvent } from './firestore-events';
import {
  checkRouteStopGeofences,
  pointAtRoute,
  type RouteDto,
} from './luanda-geofence';
import {
  computeOverviewSummary,
  getAdminOverviewVisibility,
} from './overview-types';
import { LUANDA_ROUTES } from './route-luanda';
import type { AuthCapabilities, AuthDbUser, MoBussRole } from '@/contexts/AuthContext';

const PROVISIONING_APP_NAME = 'mobus-provisioning';

async function createAuthAccountWithoutSignOut(
  email: string,
  password: string
): Promise<{ uid: string; email: string }> {
  const existing = getApps().find((a) => a.name === PROVISIONING_APP_NAME);
  const provApp = existing ?? initializeApp(firebaseConfig, PROVISIONING_APP_NAME);
  const provAuth = getAuth(provApp);
  const cred = await createUserWithEmailAndPassword(provAuth, email, password);
  const createdUid = cred.user.uid;
  const createdEmail = cred.user.email ?? email;
  try {
    await fbSignOut(provAuth);
  } catch {
    // Non-fatal cleanup on secondary auth instance
  }
  return { uid: createdUid, email: createdEmail };
}

export const ADMIN_STAFF_ROLES: MoBussRole[] = [
  'mobuss_super_admin',
  'operations_manager',
  'fleet_manager',
  'school_account_manager',
  'finance_officer',
  'safety_support_agent',
];

export function computeCapabilities(role: MoBussRole): AuthCapabilities {
  return {
    canAccessAdmin: ADMIN_STAFF_ROLES.includes(role),
    canAccessSchoolPortal: role === 'school_admin' || ADMIN_STAFF_ROLES.includes(role),
    canAccessDriverApp: role === 'driver' || role === 'mobuss_super_admin' || role === 'operations_manager',
    canManageRbac: role === 'mobuss_super_admin',
  };
}

function nextNumericId(): number {
  return Math.floor(Date.now() % 100_000_000) * 10 + Math.floor(Math.random() * 10);
}

function generateFourDigitPin(): string {
  return String(1000 + Math.floor(Math.random() * 9000));
}

function nowIso(): string {
  return new Date().toISOString();
}

function sanitizePhotoUrl(raw: unknown): string | null {
  if (raw == null) return null;
  const trimmed = String(raw).trim();
  if (!trimmed) return null;
  if (trimmed.length > 40000) {
    throw new Error('A fotografia é demasiado grande. Escolha uma imagem mais leve.');
  }
  if (
    !trimmed.startsWith('data:image/jpeg;base64,') &&
    !trimmed.startsWith('data:image/png;base64,') &&
    !trimmed.startsWith('data:image/webp;base64,') &&
    !trimmed.startsWith('https://')
  ) {
    throw new Error('Formato de imagem inválido.');
  }
  return trimmed;
}

async function syncDriverPhotoToStudentsAndTrips(
  driverId: number,
  photoUrl: string | null,
  includeTrips: boolean
): Promise<void> {
  try {
    const vehSnap = await getDocs(
      query(collection(db, 'vehicles'), where('assignedDriverId', '==', driverId), limit(20))
    );
    const routeCodes = Array.from(
      new Set(
        vehSnap.docs
          .map((d) => String((d.data() as Record<string, unknown>).routeCode ?? '').trim().toUpperCase())
          .filter(Boolean)
      )
    );
    for (const rc of routeCodes) {
      const stuSnap = await getDocs(
        query(collection(db, 'students'), where('routeCode', '==', rc), limit(100))
      );
      await Promise.all(
        stuSnap.docs.map((sd) =>
          updateDoc(doc(db, 'students', sd.id), { assignedDriverPhotoUrl: photoUrl })
        )
      );
    }
    if (includeTrips) {
      const tripSnap = await getDocs(
        query(collection(db, 'trips'), where('driverId', '==', driverId), limit(40))
      );
      await Promise.all(
        tripSnap.docs.map((td) => updateDoc(doc(db, 'trips', td.id), { driverPhotoUrl: photoUrl }))
      );
    }
  } catch {
    // Non-fatal denormalization sync (e.g. school_admin cannot update trips)
  }
}

function todayDateStr(): string {
  return new Date().toISOString().slice(0, 10);
}

async function listCol<T = Record<string, unknown>>(name: string, max = 100): Promise<T[]> {
  try {
    const snap = await getDocs(query(collection(db, name), limit(max)));
    return snap.docs.map((d) => ({ ...d.data(), _docId: d.id }) as T);
  } catch (err) {
    handleFirestoreError(err, OperationType.LIST, name);
  }
}

async function listColOptional<T = Record<string, unknown>>(name: string, max = 100): Promise<T[]> {
  try {
    const snap = await getDocs(query(collection(db, name), limit(max)));
    return snap.docs.map((d) => ({ ...d.data(), _docId: d.id }) as T);
  } catch {
    return [];
  }
}

async function writeAudit(
  user: AuthDbUser,
  action: string,
  targetEntity: string,
  targetId: string | number | null,
  summary: string
) {
  try {
    const id = nextNumericId();
    await setDoc(doc(db, 'audit_logs', String(id)), {
      id,
      actorUid: user.uid,
      actorEmail: user.email,
      actorRole: user.primaryRole,
      action,
      targetEntity,
      targetId: targetId != null ? String(targetId) : null,
      summary: summary.slice(0, 500),
      createdAt: nowIso(),
    });
  } catch {
    // Non-fatal audit write
  }
}

async function pushNotification(params: {
  userUid: string;
  type: string;
  title: string;
  body: string;
  tripId?: number | null;
  studentId?: number | null;
}) {
  try {
    const id = nextNumericId();
    const record = {
      id,
      userUid: params.userUid,
      type: params.type,
      title: params.title.slice(0, 160),
      body: params.body.slice(0, 600),
      tripId: params.tripId ?? null,
      studentId: params.studentId ?? null,
      deliveryStatus: 'in_app_only',
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'notifications', String(id)), record);
    emitTelemetryEvent('notification:created', record);
  } catch {
    // Non-fatal notification write
  }
}

// ============================================================================
// USER PROFILE SYNC (Firebase Auth -> Firestore /users/{uid})
// ============================================================================

export async function syncFirebaseUserProfile(params: {
  uid: string;
  email: string;
  displayName: string;
  emailVerified: boolean;
}): Promise<{
  user: AuthDbUser;
  school: { id: number; name: string; municipality: string } | null;
  capabilities: AuthCapabilities;
}> {
  const { uid, email, displayName, emailVerified } = params;
  const userRef = doc(db, 'users', uid);
  const existingSnap = await getDoc(userRef);
  const adminSnap = await getDoc(doc(db, 'admins', uid)).catch(() => null);
  const isBootstrap = Boolean(adminSnap?.exists());
  const iso = nowIso();

  let profileData: Record<string, unknown>;
  if (!existingSnap.exists()) {
    const numericId = isBootstrap ? 1 : nextNumericId();
    profileData = {
      uid,
      email: email || `${uid}@mobuss.ao`,
      fullName: (displayName || email.split('@')[0] || 'Utilizador MôBus').slice(0, 120),
      phone: '+244 923 000 000',
      primaryRole: isBootstrap ? 'mobuss_super_admin' : 'parent_guardian',
      active: true,
      numericId,
      schoolId: isBootstrap ? 1 : null,
      driverId: isBootstrap ? 1 : null,
      ownerId: isBootstrap ? 1 : null,
      createdAt: iso,
      updatedAt: iso,
    };
    try {
      await setDoc(userRef, profileData);
    } catch (err) {
      handleFirestoreError(err, OperationType.CREATE, `users/${uid}`);
    }
  } else {
    profileData = existingSnap.data() as Record<string, unknown>;
    if (isBootstrap && profileData.primaryRole !== 'mobuss_super_admin') {
      const upgraded: Record<string, unknown> = {
        uid,
        email: String(profileData.email ?? email ?? `${uid}@mobus.com`),
        fullName: String(profileData.fullName ?? displayName ?? 'Administrador MôBus').slice(0, 120),
        phone: profileData.phone != null ? String(profileData.phone) : '+244 923 000 000',
        primaryRole: 'mobuss_super_admin',
        active: true,
        numericId: Number(profileData.numericId ?? 1),
        schoolId: profileData.schoolId != null ? Number(profileData.schoolId) : 1,
        driverId: profileData.driverId != null ? Number(profileData.driverId) : 1,
        ownerId: profileData.ownerId != null ? Number(profileData.ownerId) : 1,
        createdAt: String(profileData.createdAt ?? iso),
        updatedAt: iso,
      };
      try {
        await setDoc(userRef, upgraded);
        profileData = upgraded;
      } catch (err) {
        handleFirestoreError(err, OperationType.UPDATE, `users/${uid}`);
      }
    }
  }

  // Run one-time staging seed if bootstrapped admin signs in
  if (isBootstrap || ADMIN_STAFF_ROLES.includes(String(profileData.primaryRole) as MoBussRole)) {
    await ensureFirestoreSeeded(uid, email).catch(() => false);
  }

  const primaryRole = String(profileData.primaryRole || 'parent_guardian') as MoBussRole;
  const authUser: AuthDbUser = {
    id: Number(profileData.numericId ?? 1),
    uid,
    username: null,
    email: String(profileData.email ?? email),
    fullName: String(profileData.fullName ?? displayName ?? 'Utilizador MôBus'),
    phone: profileData.phone ? String(profileData.phone) : null,
    primaryRole,
    active: Boolean(profileData.active ?? true),
    schoolId: profileData.schoolId != null ? Number(profileData.schoolId) : null,
    driverId: profileData.driverId != null ? Number(profileData.driverId) : null,
    ownerId: profileData.ownerId != null ? Number(profileData.ownerId) : null,
  };

  let school: { id: number; name: string; municipality: string } | null = null;
  if (authUser.schoolId) {
    try {
      const sSnap = await getDoc(doc(db, 'schools', String(authUser.schoolId)));
      if (sSnap.exists()) {
        const s = sSnap.data();
        school = {
          id: Number(s.id),
          name: String(s.name),
          municipality: String(s.municipality),
        };
      }
    } catch {
      school = null;
    }
  }

  return {
    user: authUser,
    school,
    capabilities: computeCapabilities(primaryRole),
  };
}

// ============================================================================
// PUBLIC ENDPOINTS (NO AUTH REQUIRED)
// ============================================================================

export async function fetchPublicPricingFirestore() {
  try {
    const snap = await getDoc(doc(db, 'pricing_configs', 'default'));
    if (snap.exists()) {
      return { pricing: snap.data() };
    }
  } catch {
    // Fallback to default pricing below
  }
  return {
    pricing: {
      studentMonthlyFeeAoa: 3000,
      driverMonthlyFeeAoa: 33000,
      schoolBusSingleShiftAoa: 33000,
      schoolBusDoubleShiftAoa: 33000,
      ivaPercent: 14,
      companyName: 'MôBus Angola Transporte Escolar Lda.',
      companyNif: '5417209418',
      companyAddress: 'Av. Comandante Valódia, Luanda, Angola',
      multicaixaEntityCode: '00845',
    },
  };
}

export async function submitPublicContractRequestFirestore(body: Record<string, unknown>) {
  const id = nextNumericId();
  const referenceCode = `MB-REQ-${String(id).slice(-6)}`;
  const busesRequested = Math.max(1, Number(body.busesRequested ?? 1));
  const studentsEstimate = Math.max(1, Number(body.studentsEstimate ?? 20));
  const driversRequested = Math.max(1, Number(body.driversRequested ?? busesRequested));
  const estimatedMonthlyAoa = studentsEstimate * 3000 + driversRequested * 33000;

  const payload = {
    id,
    referenceCode,
    schoolName: String(body.schoolName ?? 'Escola Nova').trim().slice(0, 160),
    municipality: String(body.municipality ?? 'Luanda').trim().slice(0, 100),
    shiftRegime: String(body.shiftRegime ?? 'both'),
    busesRequested,
    studentsEstimate,
    estimatedMonthlyAoa,
    payerPreference: String(body.payerPreference ?? 'configurable'),
    contactName: String(body.contactName ?? 'Direcção Geral').trim().slice(0, 120),
    contactPhone: String(body.contactPhone ?? '+244 900 000 000').trim().slice(0, 40),
    contactEmail: body.contactEmail ? String(body.contactEmail).trim().slice(0, 160) : null,
    notes: body.notes ? String(body.notes).trim().slice(0, 1000) : null,
    status: 'request_received',
    createdAt: nowIso(),
  };

  try {
    await setDoc(doc(db, 'contract_requests', String(id)), payload);
    return { request: payload, referenceCode };
  } catch (err) {
    handleFirestoreError(err, OperationType.CREATE, `contract_requests/${id}`);
  }
}

// ============================================================================
// SIMULATION ENGINE (Client-side Firebase live GPS updates)
// ============================================================================

const simState = {
  running: false,
  intervalId: null as ReturnType<typeof setInterval> | null,
  routeCode: 'ROTA-A',
  progressT: 0.35,
  speedMs: 2200,
};

function toFirestorePathCoords(raw: unknown): { lat: number; lng: number }[] {
  if (!Array.isArray(raw)) return [];
  return raw
    .slice(0, 200)
    .map((pt) => {
      if (Array.isArray(pt) && pt.length >= 2) {
        const lat = Number(pt[0]);
        const lng = Number(pt[1]);
        if (Number.isFinite(lat) && Number.isFinite(lng)) {
          return { lat: Number(lat.toFixed(6)), lng: Number(lng.toFixed(6)) };
        }
      } else if (pt && typeof pt === 'object') {
        const o = pt as Record<string, unknown>;
        const lat = Number(o.lat ?? o.latitude);
        const lng = Number(o.lng ?? o.longitude);
        if (Number.isFinite(lat) && Number.isFinite(lng)) {
          return { lat: Number(lat.toFixed(6)), lng: Number(lng.toFixed(6)) };
        }
      }
      return null;
    })
    .filter((pt): pt is { lat: number; lng: number } => pt !== null);
}

function toTuplePathCoords(raw: unknown): [number, number][] {
  return toFirestorePathCoords(raw).map((pt) => [pt.lat, pt.lng] as [number, number]);
}

function normalizeRouteDto(r: RouteDto): RouteDto {
  return {
    ...r,
    pathCoordinates: toTuplePathCoords(r.pathCoordinates),
    stops: Array.isArray(r.stops) ? r.stops : [],
  };
}

function getRoutePathAndStops(routes: RouteDto[], routeCode: string): { path: [number, number][]; stops: RouteDto['stops'] } {
  const found = routes.find((r) => r.code.toUpperCase() === routeCode.toUpperCase());
  const normalizedPath = found ? toTuplePathCoords(found.pathCoordinates) : [];
  if (found && normalizedPath.length >= 2) {
    return { path: normalizedPath, stops: found.stops || [] };
  }
  const fallbackKey = Object.keys(LUANDA_ROUTES).find(
    (k) => LUANDA_ROUTES[k]!.code.toUpperCase() === routeCode.toUpperCase()
  );
  const cfg = fallbackKey ? LUANDA_ROUTES[fallbackKey]! : LUANDA_ROUTES.route_a!;
  return {
    path: cfg.path,
    stops: cfg.stops.map((st, idx) => {
      const [lat, lng] = pointAtRoute(cfg.path, st.at);
      return { position: idx, name: st.name, latitude: lat, longitude: lng, scheduledTime: '07:00', geofenceRadiusM: 500 };
    }),
  };
}

function getSimStatusPayload() {
  return {
    running: simState.running,
    routeCode: simState.routeCode,
    progressT: Number(simState.progressT.toFixed(3)),
    speedMs: simState.speedMs,
  };
}

async function advanceSimulationStep(delta = 0.06, persist = true) {
  simState.progressT = (simState.progressT + delta) % 1;
  const routes = await listColOptional<RouteDto>('routes', 20);
  const { path, stops } = getRoutePathAndStops(routes, simState.routeCode);
  const [lat, lng] = pointAtRoute(path, simState.progressT);
  const latStr = lat.toFixed(6);
  const lngStr = lng.toFixed(6);
  const ts = nowIso();

  const trips = await listColOptional<Record<string, unknown>>('trips', 20);
  const matchedTrip = trips.find((t) => String(t.routeCode).toUpperCase() === simState.routeCode.toUpperCase()) ?? trips[0];

  if (matchedTrip && persist) {
    const tripId = String(matchedTrip.id);
    await updateDoc(doc(db, 'trips', tripId), {
      lastLat: latStr,
      lastLng: lngStr,
      lastLocationAt: ts,
      gpsStatus: 'live',
      state: matchedTrip.state === 'scheduled' ? 'in_progress' : matchedTrip.state,
      progressT: simState.progressT,
      updatedAt: ts,
    }).catch(() => null);
  }

  const prox = checkRouteStopGeofences(stops, lat, lng);
  emitTelemetryEvent('trip:location', {
    tripId: matchedTrip ? Number(matchedTrip.id) : 1,
    routeCode: simState.routeCode,
    lat,
    lng,
    gpsStatus: 'live',
    progressT: simState.progressT,
    nearestStop: prox.nearestStop,
  });
  if (prox.approaching500m.length > 0) {
    emitTelemetryEvent('geofence:approach_500m', {
      routeCode: simState.routeCode,
      stopName: prox.approaching500m[0]!.stopName,
      distanceMeters: prox.approaching500m[0]!.distanceMeters,
    });
  }
  emitTelemetryEvent('simulation:status', getSimStatusPayload());
  return getSimStatusPayload();
}

// ============================================================================
// MAIN FIRESTORE API DISPATCHER (mirrors /api/v1/* routes)
// ============================================================================

export async function dispatchFirestoreApi(
  user: AuthDbUser,
  rawInput: string,
  init?: RequestInit
): Promise<unknown> {
  const method = (init?.method || 'GET').toUpperCase();
  const [rawPath, rawQuery = ''] = rawInput.split('?');
  const path = rawPath.replace(/\/+$/, '');
  const params = new URLSearchParams(rawQuery);
  const body: Record<string, unknown> =
    init?.body && typeof init.body === 'string'
      ? (JSON.parse(init.body) as Record<string, unknown>)
      : {};

  // ---- Health ----
  if (path === '/api/v1/health') {
    return {
      status: 'ok',
      dbConnected: true,
      latencyMs: 12,
      service: 'MôBus Firebase Firestore API',
      timezone: 'Africa/Luanda',
      timestamp: nowIso(),
    };
  }

  // ---- Auth ----
  if (path === '/api/v1/auth/me') {
    let school: { id: number; name: string; municipality: string } | null = null;
    if (user.schoolId) {
      const sSnap = await getDoc(doc(db, 'schools', String(user.schoolId)));
      if (sSnap.exists()) {
        const s = sSnap.data();
        school = { id: Number(s.id), name: String(s.name), municipality: String(s.municipality) };
      }
    }
    return { user, school, capabilities: computeCapabilities(user.primaryRole) };
  }

  if (path === '/api/v1/auth/deletion-request' && method === 'POST') {
    await writeAudit(user, 'auth.deletion_requested', 'users', user.uid, 'Pedido de eliminação de conta registado.');
    return { ok: true, message: 'Pedido registado. A equipa MôBus responderá em até 48h.' };
  }

  if (path === '/api/v1/devices/push-token' && method === 'POST') {
    return { ok: true };
  }

  // ---- Public Pricing / Routes ----
  if (path === '/api/v1/pricing/public') {
    return fetchPublicPricingFirestore();
  }

  if (path === '/api/v1/routes' && method === 'GET') {
    const routes = await listColOptional<RouteDto>('routes', 50);
    return { routes: routes.map(normalizeRouteDto) };
  }

  // ---- Notifications ----
  if (path === '/api/v1/notifications' && method === 'GET') {
    try {
      const q = ADMIN_STAFF_ROLES.includes(user.primaryRole)
        ? query(collection(db, 'notifications'), orderBy('createdAt', 'desc'), limit(40))
        : query(collection(db, 'notifications'), where('userUid', '==', user.uid), limit(40));
      const snap = await getDocs(q);
      const items = snap.docs
        .map((d) => d.data())
        .sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
      return { notifications: items, unreadCount: items.filter((n) => !n.readAt).length };
    } catch {
      return { notifications: [], unreadCount: 0 };
    }
  }

  const notifReadMatch = /^\/api\/v1\/notifications\/([^/]+)\/read$/.exec(path);
  if (notifReadMatch && (method === 'POST' || method === 'PATCH')) {
    const id = notifReadMatch[1]!;
    await updateDoc(doc(db, 'notifications', id), { readAt: nowIso() }).catch(() => null);
    return { ok: true };
  }

  // ---- Guardian Dashboard & Actions ----
  if (path === '/api/v1/guardian/dashboard') {
    const [allStudents, allTrips, allRoutes, allVehicles, allDrivers, allSchools, allInvoices] =
      await Promise.all([
        ADMIN_STAFF_ROLES.includes(user.primaryRole)
          ? listColOptional<Record<string, unknown>>('students', 50)
          : getDocs(query(collection(db, 'students'), where('guardianUid', '==', user.uid), limit(20)))
              .then((s) => s.docs.map((d) => d.data() as Record<string, unknown>))
              .catch(() => []),
        listColOptional<Record<string, unknown>>('trips', 50),
        listColOptional<RouteDto>('routes', 20).then((list) => list.map(normalizeRouteDto)),
        ADMIN_STAFF_ROLES.includes(user.primaryRole) ? listColOptional<Record<string, unknown>>('vehicles', 50) : Promise.resolve([]),
        ADMIN_STAFF_ROLES.includes(user.primaryRole) ? listColOptional<Record<string, unknown>>('drivers', 50) : Promise.resolve([]),
        listColOptional<Record<string, unknown>>('schools', 20),
        ADMIN_STAFF_ROLES.includes(user.primaryRole)
          ? listColOptional<Record<string, unknown>>('invoices', 50)
          : getDocs(query(collection(db, 'invoices'), where('guardianUid', '==', user.uid), limit(20)))
              .then((s) => s.docs.map((d) => d.data() as Record<string, unknown>))
              .catch(() => []),
      ]);

    const schoolMap = new Map(allSchools.map((s) => [Number(s.id), s]));
    const vehicleMap = new Map(allVehicles.map((v) => [Number(v.id), v]));
    const driverMap = new Map(allDrivers.map((d) => [Number(d.id), d]));

    const pricingPayload = await fetchPublicPricingFirestore();
    const pricing = pricingPayload.pricing as Record<string, unknown>;

    const enrichedStudents = allStudents.map((st) => {
      const matchedTrip = allTrips.find((t) => String(t.routeCode).toUpperCase() === String(st.routeCode).toUpperCase()) ?? null;
      const veh = matchedTrip?.vehicleId ? vehicleMap.get(Number(matchedTrip.vehicleId)) : null;
      const drv = matchedTrip?.driverId ? driverMap.get(Number(matchedTrip.driverId)) : null;
      const school = schoolMap.get(Number(st.schoolId));
      const matchedRoute = allRoutes.find((r) => r.code.toUpperCase() === String(st.routeCode).toUpperCase()) ?? null;
      const resolvedFleetNumber =
        veh?.fleetNumber != null
          ? Number(veh.fleetNumber)
          : matchedTrip?.fleetNumber != null
            ? Number(matchedTrip.fleetNumber)
            : st.assignedFleetNumber != null
              ? Number(st.assignedFleetNumber)
              : null;
      const resolvedVehiclePlate =
        veh?.plate != null
          ? String(veh.plate)
          : matchedTrip?.vehiclePlate != null
            ? String(matchedTrip.vehiclePlate)
            : st.assignedVehiclePlate != null
              ? String(st.assignedVehiclePlate)
              : null;
      const resolvedDriverName =
        drv?.fullName != null
          ? String(drv.fullName)
          : matchedTrip?.driverName != null
            ? String(matchedTrip.driverName)
            : st.assignedDriverName != null
              ? String(st.assignedDriverName)
              : null;
      const resolvedDriverPhone =
        drv?.phone != null
          ? String(drv.phone)
          : matchedTrip?.driverPhone != null
            ? String(matchedTrip.driverPhone)
            : st.assignedDriverPhone != null
              ? String(st.assignedDriverPhone)
              : null;
      const resolvedDriverPhotoUrl =
        drv?.photoUrl != null
          ? String(drv.photoUrl)
          : matchedTrip?.driverPhotoUrl != null
            ? String(matchedTrip.driverPhotoUrl)
            : st.assignedDriverPhotoUrl != null
              ? String(st.assignedDriverPhotoUrl)
              : null;

      const tripObj = matchedTrip
        ? {
            ...matchedTrip,
            id: Number(matchedTrip.id),
            tripCode: String(matchedTrip.tripCode ?? ''),
            routeName: String(matchedTrip.routeName ?? matchedRoute?.name ?? st.routeCode),
            legType: String(matchedTrip.legType ?? 'morning'),
            state: String(matchedTrip.state ?? 'scheduled'),
            gpsStatus: String(matchedTrip.gpsStatus ?? 'unavailable'),
            lastLat: matchedTrip.lastLat != null ? String(matchedTrip.lastLat) : null,
            lastLng: matchedTrip.lastLng != null ? String(matchedTrip.lastLng) : null,
            lastLocationAt: matchedTrip.lastLocationAt != null ? String(matchedTrip.lastLocationAt) : null,
            delayReason: matchedTrip.delayReason != null ? String(matchedTrip.delayReason) : null,
            delayNote: matchedTrip.delayNote != null ? String(matchedTrip.delayNote) : null,
            delayReportedAt: matchedTrip.delayReportedAt != null ? String(matchedTrip.delayReportedAt) : null,
            vehiclePlate: resolvedVehiclePlate,
            fleetNumber: resolvedFleetNumber,
            busNumber: resolvedFleetNumber,
            plate: resolvedVehiclePlate,
            driverName: resolvedDriverName,
            driverPhone: resolvedDriverPhone,
            driverPhotoUrl: resolvedDriverPhotoUrl,
          }
        : null;
      return {
        ...st,
        photoUrl: st.photoUrl != null ? String(st.photoUrl) : null,
        assignedDriverName: resolvedDriverName,
        assignedDriverPhone: resolvedDriverPhone,
        assignedDriverPhotoUrl: resolvedDriverPhotoUrl,
        assignedFleetNumber: resolvedFleetNumber,
        assignedVehiclePlate: resolvedVehiclePlate,
        schoolName: school?.name ?? st.schoolName ?? 'Escola Parceira',
        routeName: matchedRoute?.name ?? st.routeCode,
        route: matchedRoute,
        pinMasked: st.handoverPinMasked ?? '••••',
        activePinStatus: st.handoverPinStatus ?? 'active',
        pin: st.handoverPin ?? null,
        handoverCredential: {
          maskedDisplay: String(st.handoverPinMasked ?? '••••'),
          status: String(st.handoverPinStatus ?? 'active'),
          expiresAt: new Date(Date.now() + 24 * 3600_000).toISOString(),
          tripScope: String(st.pinPolicy ?? 'both'),
          lockedUntil: null,
        },
        activeTrip: tripObj,
        trip: tripObj,
      };
    });

    return {
      guardian: {
        id: user.id,
        fullName: user.fullName,
        phone: user.phone ?? '+244 923 555 111',
        email: user.email,
      },
      pricing: {
        studentMonthlyFeeAoa: Number(pricing.studentMonthlyFeeAoa ?? 3000),
        multicaixaEntityCode: String(pricing.multicaixaEntityCode ?? '00845'),
      },
      students: enrichedStudents,
      trips: allTrips,
      routes: allRoutes,
      invoices: allInvoices,
    };
  }

  if (path === '/api/v1/guardian/handover-credentials/rotate' && method === 'POST') {
    const studentId = Number(body.studentId);
    if (!studentId) throw new Error('studentId obrigatório.');
    const pin = generateFourDigitPin();
    const expiresAt = new Date(Date.now() + 24 * 3600_000).toISOString();
    await updateDoc(doc(db, 'students', String(studentId)), {
      handoverPin: pin,
      handoverPinStatus: 'active',
      handoverPinMasked: '••••',
      handoverPinRotatedAt: nowIso(),
    });
    await writeAudit(user, 'pin.rotated_by_guardian', 'students', studentId, 'Encarregado gerou novo PIN de segurança.');
    return {
      pin,
      tripScope: 'both',
      expiresAt,
      message: 'Novo PIN de segurança gerado. Partilhe apenas com o motorista no embarque/desembarque.',
    };
  }

  const guardianStudentPhotoMatch = /^\/api\/v1\/guardian\/students\/(\d+)\/photo$/.exec(path);
  if (guardianStudentPhotoMatch && (method === 'PATCH' || method === 'POST')) {
    const studentId = guardianStudentPhotoMatch[1]!;
    const photoUrl = body.photoUrl == null ? '' : String(body.photoUrl).trim();
    if (photoUrl.length > 40000) {
      throw new Error('A imagem é demasiado grande. Escolha uma fotografia mais leve.');
    }
    if (
      photoUrl &&
      !photoUrl.startsWith('data:image/jpeg;base64,') &&
      !photoUrl.startsWith('data:image/png;base64,') &&
      !photoUrl.startsWith('data:image/webp;base64,') &&
      !photoUrl.startsWith('https://')
    ) {
      throw new Error('Formato de imagem inválido.');
    }
    await updateDoc(doc(db, 'students', studentId), {
      photoUrl: photoUrl || null,
    });
    return {
      ok: true,
      photoUrl: photoUrl || null,
      message: photoUrl ? 'Fotografia do educando atualizada.' : 'Fotografia removida.',
    };
  }

  if (path === '/api/v1/guardian/absences' && method === 'POST') {
    const studentId = Number(body.studentId);
    const reason = String(body.reason ?? 'Ausência comunicada pelo encarregado').trim();
    const eventId = String(body.eventId || `abs-${Date.now()}`);
    if (!studentId) throw new Error('studentId obrigatório.');
    const id = nextNumericId();
    await setDoc(doc(db, 'attendance_events', String(id)), {
      id,
      eventId,
      studentId,
      actorUid: user.uid,
      eventType: 'absent',
      occurredAt: nowIso(),
      verificationResult: 'accepted',
      notes: reason.slice(0, 400),
    });
    await updateDoc(doc(db, 'students', String(studentId)), {
      currentJourneyState: 'absent',
      absentDate: todayDateStr(),
    });
    emitTelemetryEvent('attendance:updated', { studentId, eventType: 'absent' });
    return {
      ok: true,
      studentId,
      eventType: 'absent',
      message: 'Ausência registada e comunicada à operação.',
    };
  }

  if (path === '/api/v1/guardian/payment-intents' && method === 'POST') {
    const pricingPayload = await fetchPublicPricingFirestore();
    const pricing = pricingPayload.pricing as Record<string, unknown>;
    const entity = String(pricing.multicaixaEntityCode ?? '00845');
    const defaultFee = Number(pricing.studentMonthlyFeeAoa ?? 3000);
    const ivaPercent = Number(pricing.ivaPercent ?? 14);
    const id = nextNumericId();
    const amountAoa = Math.max(100, Number(body.amountAoa ?? defaultFee));
    const refPin = `${String(100 + Math.floor(Math.random() * 899))} ${String(100 + Math.floor(Math.random() * 899))} ${String(100 + Math.floor(Math.random() * 899))}`;
    const invoice = {
      id,
      invoiceNumber: `FT-MB-${todayDateStr().slice(0, 4)}-${String(id).slice(-4)}`,
      schoolId: user.schoolId ?? 1,
      guardianUid: user.uid,
      studentId: body.studentId ? Number(body.studentId) : null,
      studentName: String(body.studentName ?? 'Aluno MôBus'),
      guardianName: user.fullName,
      payerType: 'guardian',
      phone: String(body.phone ?? user.phone ?? '+244 923 000 000'),
      description: 'Transporte escolar – mensalidade',
      amountAoa,
      ivaPercent,
      paymentMethod: String(body.paymentMethod ?? 'multicaixa_express_entity'),
      paymentEntity: entity,
      paymentReferencePin: refPin,
      status: 'pending_provider',
      fiscalStatus: 'proforma_unverified',
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'invoices', String(id)), invoice);
    return {
      invoice,
      entity,
      reference: refPin,
      paymentEntity: entity,
      paymentReferencePin: refPin,
      amountAoa,
      message: `Referência Multicaixa gerada: Entidade ${entity} · PIN ${refPin}.`,
    };
  }

  // ---- Driver Dashboard & Actions ----
  if (path === '/api/v1/driver/dashboard') {
    const [allTrips, allStudents, allRoutes, allVehicles, allDrivers] = await Promise.all([
      listColOptional<Record<string, unknown>>('trips', 50),
      listColOptional<Record<string, unknown>>('students', 100),
      listColOptional<RouteDto>('routes', 20).then((list) => list.map(normalizeRouteDto)),
      listColOptional<Record<string, unknown>>('vehicles', 50),
      listColOptional<Record<string, unknown>>('drivers', 50),
    ]);
    const myDriver =
      allDrivers.find((d) => Number(d.id) === user.driverId) ??
      allDrivers[0] ?? {
        id: 1,
        fullName: user.fullName,
        phone: user.phone ?? '+244 923 456 789',
        verificationStatus: 'verified',
        availabilityStatus: 'in_service',
      };
    const driverTrips = allTrips.filter((t) => Number(t.driverId) === Number(myDriver.id));
    const orderedTrips = driverTrips.length > 0
      ? [...driverTrips, ...allTrips.filter((t) => Number(t.driverId) !== Number(myDriver.id))]
      : allTrips;
    const activeTrip = orderedTrips[0] ?? null;
    const assignedVehicle =
      allVehicles.find((v) => Number(v.id) === Number(activeTrip?.vehicleId)) ??
      allVehicles.find((v) => Number(v.assignedDriverId) === Number(myDriver.id)) ??
      allVehicles[0] ??
      null;
    const routeCode = String(activeTrip?.routeCode ?? assignedVehicle?.routeCode ?? 'ROTA-A');
    const activeRoute =
      allRoutes.find((r) => r.code.toUpperCase() === routeCode.toUpperCase()) ?? allRoutes[0] ?? null;
    const manifest = allStudents.filter(
      (st) => String(st.routeCode).toUpperCase() === routeCode.toUpperCase()
    );

    return {
      driver: myDriver,
      vehicle: assignedVehicle,
      trip: activeTrip,
      trips: orderedTrips,
      route: activeRoute,
      assignedRoute: activeRoute,
      routes: allRoutes,
      manifest,
      students: manifest,
    };
  }

  if (path === '/api/v1/driver/handover/validate' && method === 'POST') {
    const studentId = Number(body.studentId);
    const pin = String(body.pin ?? '').trim();
    const phase = String(body.pinPhase ?? body.phase ?? 'dropoff');
    const tripId = body.tripId ? Number(body.tripId) : null;
    if (!studentId || !pin) throw new Error('Aluno e PIN de 4 dígitos obrigatórios.');

    const snap = await getDoc(doc(db, 'students', String(studentId)));
    if (!snap.exists()) throw new Error('Aluno não encontrado.');
    const student = snap.data();
    const expectedPin = String(student.handoverPin ?? '');
    const isValid = expectedPin === pin;

    const eventId = `pin-${Date.now()}`;
    const evId = nextNumericId();
    await setDoc(doc(db, 'attendance_events', String(evId)), {
      id: evId,
      eventId,
      tripId,
      studentId,
      actorUid: user.uid,
      eventType: isValid ? (phase === 'boarding' ? 'boarded' : 'handed_over') : 'pin_failed',
      pinPhase: phase,
      verificationResult: isValid ? 'valid' : 'invalid',
      occurredAt: nowIso(),
      notes: isValid ? `PIN validado (${phase}).` : 'PIN incorreto.',
    });

    if (!isValid) {
      await updateDoc(doc(db, 'students', String(studentId)), {
        currentJourneyState: 'verification_failed',
      });
      throw new Error('PIN inválido. Confirme o código de 4 dígitos com o encarregado.');
    }

    const nextJourney = phase === 'boarding' ? 'boarded' : 'handed_over';
    await updateDoc(doc(db, 'students', String(studentId)), {
      currentJourneyState: nextJourney,
      handoverPinStatus: phase === 'dropoff' ? 'used' : 'active',
    });

    if (student.guardianUid) {
      await pushNotification({
        userUid: String(student.guardianUid),
        type: phase === 'boarding' ? 'boarded' : 'handed_over',
        title: phase === 'boarding' ? 'Embarque validado' : 'Entrega segura confirmada',
        body: `${String(student.fullName)} — ${phase === 'boarding' ? 'embarque' : 'entrega'} confirmado via PIN.`,
        tripId,
        studentId,
      });
    }

    emitTelemetryEvent('pin:validated', { studentId, tripId, phase, valid: true });
    emitTelemetryEvent('attendance:updated', { studentId, eventType: nextJourney });
    return { valid: true, status: nextJourney, message: 'PIN validado com sucesso.' };
  }

  if (path === '/api/v1/driver/location-batches' && method === 'POST') {
    const tripId = Number(body.tripId ?? 1);
    const points = Array.isArray(body.points) ? (body.points as Array<Record<string, unknown>>) : [];
    const lastPt = points[points.length - 1] ?? body;
    const lat = Number(lastPt.lat ?? lastPt.latitude ?? -8.8383);
    const lng = Number(lastPt.lng ?? lastPt.longitude ?? 13.2344);
    await updateDoc(doc(db, 'trips', String(tripId)), {
      lastLat: lat.toFixed(6),
      lastLng: lng.toFixed(6),
      lastLocationAt: nowIso(),
      gpsStatus: 'live',
      updatedAt: nowIso(),
    }).catch(() => null);
    emitTelemetryEvent('trip:location', { tripId, lat, lng, gpsStatus: 'live' });
    return { ok: true, accepted: points.length || 1 };
  }

  const tripTransitionMatch = /^\/api\/v1\/driver\/trips\/(\d+)\/transition$/.exec(path);
  if (tripTransitionMatch && method === 'POST') {
    const tripId = Number(tripTransitionMatch[1]);
    const nextState = String(body.nextState ?? 'in_progress');
    const currentSnap = await getDoc(doc(db, 'trips', String(tripId)));
    const current = currentSnap.data();
    if (nextState === 'completed' && current && current.emptyBusSweepVerified !== true) {
      throw new Error('Confirme primeiro a inspeção anti-esquecimento (Autocarro Vazio) antes de concluir a viagem.');
    }
    await updateDoc(doc(db, 'trips', String(tripId)), {
      state: nextState,
      updatedAt: nowIso(),
    });
    const updated = (await getDoc(doc(db, 'trips', String(tripId)))).data();
    if ((nextState === 'in_progress' || nextState === 'return_in_progress') && updated?.routeCode) {
      const routeCode = String(updated.routeCode).toUpperCase();
      const routeStudents = (await listColOptional<Record<string, unknown>>('students', 100)).filter(
        (s) => String(s.routeCode).toUpperCase() === routeCode && s.guardianUid
      );
      await Promise.all(
        routeStudents.map((s) =>
          pushNotification({
            userUid: String(s.guardianUid),
            type: 'trip_started',
            title: nextState === 'return_in_progress' ? 'Viagem de regresso iniciada' : 'Autocarro a caminho',
            body: `A rota ${routeCode} iniciou viagem. Acompanhe no mapa em tempo real.`,
            tripId,
            studentId: Number(s.id),
          })
        )
      );
    }
    emitTelemetryEvent('trip:state', { tripId, state: nextState });
    await writeAudit(user, 'trip.state_changed', 'trips', tripId, `Estado alterado para ${nextState}.`);
    return { trip: updated };
  }

  const tripSweepMatch = /^\/api\/v1\/driver\/trips\/(\d+)\/empty-sweep$/.exec(path);
  if (tripSweepMatch && method === 'POST') {
    const tripId = Number(tripSweepMatch[1]);
    await updateDoc(doc(db, 'trips', String(tripId)), {
      emptyBusSweepVerified: true,
      emptyBusSweepAt: nowIso(),
      updatedAt: nowIso(),
    });
    const updated = (await getDoc(doc(db, 'trips', String(tripId)))).data();
    await writeAudit(user, 'trip.empty_sweep_verified', 'trips', tripId, 'Inspeção anti-esquecimento verificada.');
    return { trip: updated, ok: true };
  }

  const tripDelayMatch = /^\/api\/v1\/driver\/trips\/(\d+)\/delay-report$/.exec(path);
  if (tripDelayMatch && method === 'POST') {
    const tripId = Number(tripDelayMatch[1]);
    const reason = String(body.reason ?? 'trânsito intenso');
    const note = body.note ? String(body.note).slice(0, 400) : null;
    const lat = body.latitude != null && Number.isFinite(Number(body.latitude)) ? Number(body.latitude) : null;
    const lng = body.longitude != null && Number.isFinite(Number(body.longitude)) ? Number(body.longitude) : null;
    const patch: Record<string, unknown> = {
      state: 'delayed',
      delayReason: reason,
      delayNote: note,
      delayReportedAt: nowIso(),
      updatedAt: nowIso(),
    };
    if (lat != null && lng != null) {
      patch.lastLat = lat.toFixed(6);
      patch.lastLng = lng.toFixed(6);
      patch.lastLocationAt = nowIso();
      patch.gpsStatus = 'live';
    }
    await updateDoc(doc(db, 'trips', String(tripId)), patch);
    const updated = (await getDoc(doc(db, 'trips', String(tripId)))).data();
    if (updated?.routeCode) {
      const routeCode = String(updated.routeCode).toUpperCase();
      const routeStudents = (await listColOptional<Record<string, unknown>>('students', 100)).filter(
        (s) => String(s.routeCode).toUpperCase() === routeCode && s.guardianUid
      );
      await Promise.all(
        routeStudents.map((s) =>
          pushNotification({
            userUid: String(s.guardianUid),
            type: 'delay',
            title: `Atraso na rota ${routeCode}`,
            body: `Motivo: ${reason}.${note ? ` ${note}` : ''}`,
            tripId,
            studentId: Number(s.id),
          })
        )
      );
    }
    emitTelemetryEvent('trip:state', { tripId, state: 'delayed', delayReason: reason, delayNote: note });
    return { ok: true, message: `Alerta de atraso (${reason}) enviado aos encarregados.` };
  }

  const tripAttendanceMatch = /^\/api\/v1\/driver\/trips\/(\d+)\/attendance-events$/.exec(path);
  if (tripAttendanceMatch && method === 'POST') {
    const tripId = Number(tripAttendanceMatch[1]);
    const studentId = Number(body.studentId);
    const eventType = String(body.eventType ?? 'boarded');
    const id = nextNumericId();
    await setDoc(doc(db, 'attendance_events', String(id)), {
      id,
      eventId: String(body.eventId ?? `att-${id}`),
      tripId,
      studentId,
      actorUid: user.uid,
      eventType,
      occurredAt: nowIso(),
      verificationResult: 'accepted',
      notes: body.notes ? String(body.notes).slice(0, 400) : null,
    });
    if (studentId) {
      await updateDoc(doc(db, 'students', String(studentId)), {
        currentJourneyState: eventType,
      }).catch(() => null);
    }
    emitTelemetryEvent('attendance:updated', { tripId, studentId, eventType });
    return { ok: true, id };
  }

  // ---- Incidents ----
  if (path === '/api/v1/incidents' && method === 'POST') {
    const id = nextNumericId();
    const incident = {
      id,
      tripId: body.tripId ? Number(body.tripId) : null,
      schoolId: body.schoolId ? Number(body.schoolId) : user.schoolId ?? 1,
      busNumber: body.busNumber ? Number(body.busNumber) : 12,
      routeCode: body.routeCode ? String(body.routeCode) : 'ROTA-A',
      category: String(body.category ?? 'general_sos'),
      severity: String(body.severity ?? 'high'),
      description: String(body.description ?? 'Ocorrência reportada').slice(0, 1000),
      reporterName: user.fullName,
      reporterRole: user.primaryRole,
      reporterUid: user.uid,
      status: 'new',
      createdAt: nowIso(),
      updatedAt: nowIso(),
    };
    await setDoc(doc(db, 'incidents', String(id)), incident);
    emitTelemetryEvent('incident:created', incident);
    return { incident };
  }

  // ---- Vehicle Owner Dashboard ----
  if (path === '/api/v1/owner/dashboard') {
    const [owners, vehicles, drivers, trips] = await Promise.all([
      listColOptional<Record<string, unknown>>('vehicle_owners', 20),
      listColOptional<Record<string, unknown>>('vehicles', 50),
      listColOptional<Record<string, unknown>>('drivers', 50),
      listColOptional<Record<string, unknown>>('trips', 50),
    ]);
    const owner = owners.find((o) => Number(o.id) === user.ownerId) ?? owners[0] ?? {
      id: 1,
      fullName: user.fullName,
      ownerType: 'independent',
      monthlySettlementAoa: 240000,
    };
    const driverMap = new Map(drivers.map((d) => [Number(d.id), d]));
    const ownerVehicles: Array<Record<string, unknown>> = vehicles.map((v) => {
      const drv = driverMap.get(Number(v.assignedDriverId));
      const tr = trips.find((t) => Number(t.vehicleId) === Number(v.id));
      return {
        ...v,
        assignedDriverName: drv?.fullName ?? 'Por alocar',
        assignedDriverPhone: drv?.phone ?? '—',
        activeTripCode: tr?.tripCode ?? null,
        activeTripState: tr?.state ?? null,
      };
    });
    return {
      owner,
      vehicles: ownerVehicles,
      summary: {
        totalVehicles: ownerVehicles.length,
        activeVehicles: ownerVehicles.filter((v) => ['assigned', 'on_trip', 'available'].includes(String(v.status))).length,
        dnvtValidCount: ownerVehicles.filter((v) => v.dnvtStatus === 'valid').length,
        insuranceValidCount: ownerVehicles.filter((v) => v.insuranceStatus === 'valid').length,
        estimatedMonthlySettlementAoa: ownerVehicles.length * 240000,
      },
    };
  }

  // ---- School Portal ----
  if (path === '/api/v1/school/portal') {
    const schoolIdParam = Number(params.get('schoolId')) || user.schoolId || 1;
    const [allSchools, allContracts, allStudents, allVehicles, allDrivers, allTrips, allRoutes, allSchedules, allRequests, allIncidents] =
      await Promise.all([
        listColOptional<Record<string, unknown>>('schools', 50),
        listColOptional<Record<string, unknown>>('contracts', 50),
        listColOptional<Record<string, unknown>>('students', 150),
        listColOptional<Record<string, unknown>>('vehicles', 100),
        listColOptional<Record<string, unknown>>('drivers', 100),
        listColOptional<Record<string, unknown>>('trips', 50),
        listColOptional<RouteDto>('routes', 30),
        listColOptional<Record<string, unknown>>('route_schedules', 50),
        listColOptional<Record<string, unknown>>('transport_change_requests', 50),
        listColOptional<Record<string, unknown>>('incidents', 50),
      ]);

    const school = allSchools.find((s) => Number(s.id) === schoolIdParam) ?? allSchools[0] ?? {
      id: schoolIdParam,
      name: 'Escola Primária do Morro Bento',
      municipality: 'Talatona',
    };
    const sid = Number(school.id);
    const schoolStudents = allStudents.filter((s) => Number(s.schoolId) === sid);
    const schoolVehicles = allVehicles
      .filter((v) => Number(v.assignedSchoolId) === sid)
      .map((v) => {
        const drv = allDrivers.find((d) => Number(d.id) === Number(v.assignedDriverId));
        return {
          ...v,
          driverName: drv?.fullName ?? 'Sem motorista',
          canManage: true,
          isReadOnly: false,
        };
      });
    const schoolDrivers = allDrivers
      .filter((d) => Number(d.employerSchoolId) === sid || d.employerType === 'mobuss')
      .map((d) => {
        const veh = allVehicles.find((v) => Number(v.assignedDriverId) === Number(d.id));
        return {
          ...d,
          canManage: Number(d.employerSchoolId) === sid,
          isReadOnly: Number(d.employerSchoolId) !== sid,
          hasLogin: Boolean(d.loginActive),
          assignedVehiclePlate: veh?.plate ?? null,
          assignedVehicleFleetNumber: veh?.fleetNumber ?? null,
          assignedRouteCode: veh?.routeCode ?? null,
        };
      });
    const schoolParentsQuery = query(
      collection(db, 'users'),
      where('schoolId', '==', sid),
      where('primaryRole', '==', 'parent_guardian'),
      limit(100)
    );
    const schoolParentsRaw = await getDocs(schoolParentsQuery)
      .then((snap) => snap.docs.map((d) => d.data() as Record<string, unknown>))
      .catch(() => [] as Record<string, unknown>[]);

    const schoolParents = schoolParentsRaw.map((p) => {
      const pUid = String(p.uid ?? '');
      const linked = schoolStudents.filter((s) => String(s.guardianUid ?? '') === pUid);
      return {
        uid: pUid,
        id: Number(p.numericId ?? 0),
        fullName: String(p.fullName ?? 'Encarregado'),
        email: String(p.email ?? ''),
        phone: String(p.phone ?? ''),
        active: p.active !== false,
        schoolId: Number(p.schoolId ?? sid),
        linkedStudentIds: linked.map((s) => Number(s.id)),
        linkedStudentNames: linked.map((s) => String(s.fullName ?? '')),
        createdAt: String(p.createdAt ?? ''),
      };
    });

    const schoolContracts = allContracts.filter((c) => Number(c.schoolId) === sid);
    const schoolTrips = allTrips.filter((t) => Number(t.schoolId) === sid);
    const schoolSchedules = allSchedules.filter((s) => Number(s.schoolId) === sid);
    const schoolRequests = allRequests.filter((r) => Number(r.schoolId) === sid);
    const schoolIncidents = allIncidents.filter((i) => Number(i.schoolId) === sid);
    const visibility = getAdminOverviewVisibility(user.primaryRole);

    return {
      school,
      availableSchools: allSchools,
      contracts: schoolContracts,
      students: schoolStudents,
      parents: schoolParents,
      vehicles: schoolVehicles,
      drivers: schoolDrivers,
      trips: schoolTrips,
      routes: allRoutes.map(normalizeRouteDto),
      routeSchedules: schoolSchedules,
      changeRequests: schoolRequests,
      incidents: schoolIncidents,
      overviewSummary: computeOverviewSummary({
        scope: 'school',
        schoolId: sid,
        visibility,
        dbReachable: true,
        dbLatencyMs: 12,
        contracts: schoolContracts as never[],
        pendingContractRequestsCount: 0,
        students: schoolStudents as never[],
        vehicles: schoolVehicles as never[],
        drivers: schoolDrivers as never[],
        trips: schoolTrips as never[],
        incidents: schoolIncidents as never[],
        invoices: [],
      }),
    };
  }

  if (path === '/api/v1/school/students' && method === 'POST') {
    const id = nextNumericId();
    const sid = Number(body.schoolId ?? user.schoolId ?? 1);
    const pin = generateFourDigitPin();
    const requestedGuardianUid = String(body.guardianUid ?? '').trim();
    const photoUrl = body.photoUrl !== undefined ? sanitizePhotoUrl(body.photoUrl) : null;
    const student = {
      id,
      fullName: String(body.fullName ?? 'Novo Aluno').trim(),
      schoolId: sid,
      routeCode: String(body.routeCode ?? 'ROTA-A').trim().toUpperCase(),
      stopName: String(body.stopName ?? 'Mutamba').trim(),
      stopIndex: Number(body.stopIndex ?? 0),
      shift: String(body.shift ?? 'both'),
      enrollmentStatus: 'active',
      currentJourneyState: 'expected',
      pinPolicy: String(body.pinPolicy ?? 'both'),
      guardianUid: requestedGuardianUid || user.uid,
      guardianName: String(body.guardianName ?? 'Encarregado').trim(),
      guardianPhone: String(body.guardianPhone ?? '+244 923 000 000').trim(),
      guardianEmail: body.guardianEmail ? String(body.guardianEmail).trim().toLowerCase() : null,
      photoUrl,
      handoverPin: pin,
      handoverPinStatus: 'active',
      handoverPinMasked: '••••',
      handoverPinRotatedAt: nowIso(),
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'students', String(id)), student);
    return {
      student,
      initialPin: pin,
      message: requestedGuardianUid
        ? `Aluno registado e alocado ao encarregado. PIN inicial: ${pin}`
        : `Aluno registado com sucesso. PIN inicial: ${pin}`,
    };
  }

  const schoolStudentEditMatch = /^\/api\/v1\/school\/students\/(\d+)$/.exec(path);
  if (schoolStudentEditMatch && (method === 'PATCH' || method === 'PUT')) {
    const patch: Record<string, unknown> = {};
    if (body.fullName !== undefined) patch.fullName = String(body.fullName).trim();
    if (body.routeCode !== undefined) patch.routeCode = String(body.routeCode).trim().toUpperCase();
    if (body.stopName !== undefined) patch.stopName = String(body.stopName).trim();
    if (body.shift !== undefined && ['morning', 'afternoon', 'both'].includes(String(body.shift))) {
      patch.shift = String(body.shift);
    }
    if (body.pinPolicy !== undefined && ['boarding', 'dropoff', 'both'].includes(String(body.pinPolicy))) {
      patch.pinPolicy = String(body.pinPolicy);
    }
    if (body.guardianName !== undefined) patch.guardianName = String(body.guardianName).trim();
    if (body.guardianPhone !== undefined) patch.guardianPhone = String(body.guardianPhone).trim();
    if (body.guardianEmail !== undefined) {
      patch.guardianEmail = String(body.guardianEmail).trim().toLowerCase() || null;
    }
    if (body.photoUrl !== undefined) {
      patch.photoUrl = sanitizePhotoUrl(body.photoUrl);
    }
    await updateDoc(doc(db, 'students', schoolStudentEditMatch[1]!), patch);
    return { ok: true, message: 'Dados do educando atualizados com sucesso.' };
  }

  const schoolLinkGuardianMatch = /^\/api\/v1\/school\/students\/(\d+)\/link-guardian$/.exec(path);
  if (schoolLinkGuardianMatch && method === 'POST') {
    const email = String(body.guardianEmail ?? '').trim().toLowerCase();
    const patch: Record<string, unknown> = {
      guardianName: String(body.guardianName ?? 'Encarregado').trim(),
      guardianPhone: String(body.guardianPhone ?? '+244 923 000 000').trim(),
      guardianEmail: email || null,
    };
    if (body.guardianUid && String(body.guardianUid).trim().length > 0) {
      patch.guardianUid = String(body.guardianUid).trim();
    }
    await updateDoc(doc(db, 'students', schoolLinkGuardianMatch[1]!), patch);
    return {
      ok: true,
      message: email
        ? `Encarregado (${email}) vinculado ao aluno.`
        : 'Dados do encarregado atualizados.',
    };
  }

  if (path === '/api/v1/school/parents' && method === 'POST') {
    const sid = Number(user.primaryRole === 'school_admin' ? user.schoolId : (body.schoolId ?? user.schoolId ?? 1));
    const fullName = String(body.fullName ?? '').trim();
    const email = String(body.email ?? '').trim().toLowerCase();
    const phone = String(body.phone ?? '+244 923 000 000').trim();
    const password = String(body.password ?? '').trim();
    if (!fullName || !email || !email.includes('@')) {
      throw new Error('Preencha o nome completo e um e-mail válido.');
    }
    if (password.length < 6) {
      throw new Error('A palavra-passe inicial deve ter pelo menos 6 caracteres.');
    }
    const { uid: newUid } = await createAuthAccountWithoutSignOut(email, password);
    const numericId = nextNumericId();
    const iso = nowIso();
    const userDoc = {
      uid: newUid,
      numericId,
      email,
      fullName,
      phone,
      primaryRole: 'parent_guardian',
      active: true,
      schoolId: sid,
      createdAt: iso,
      updatedAt: iso,
    };
    await setDoc(doc(db, 'users', newUid), userDoc);

    const studentIds = Array.isArray(body.studentIds)
      ? body.studentIds.map((x) => Number(x)).filter((n) => Number.isFinite(n) && n > 0)
      : [];
    for (const stId of studentIds) {
      await updateDoc(doc(db, 'students', String(stId)), {
        guardianUid: newUid,
        guardianName: fullName,
        guardianPhone: phone,
        guardianEmail: email,
      });
    }
    await writeAudit(
      user,
      'school.parent_created',
      'users',
      newUid,
      `Encarregado "${fullName}" (${email}) criado para a escola #${sid}${studentIds.length ? ` e vinculado a ${studentIds.length} aluno(s)` : ''}.`
    );
    return {
      parent: userDoc,
      message: `Encarregado ${fullName} criado com sucesso! Já pode iniciar sessão na App Cliente com ${email}.`,
    };
  }

  const schoolParentMatch = /^\/api\/v1\/school\/parents\/([a-zA-Z0-9_-]+)$/.exec(path);
  if (schoolParentMatch && (method === 'PATCH' || method === 'PUT')) {
    const parentUid = schoolParentMatch[1]!;
    const patch: Record<string, unknown> = { updatedAt: nowIso() };
    if (typeof body.fullName === 'string' && body.fullName.trim()) {
      patch.fullName = body.fullName.trim();
    }
    if (typeof body.phone === 'string') {
      patch.phone = body.phone.trim();
    }
    if (typeof body.active === 'boolean') {
      patch.active = body.active;
    }
    await updateDoc(doc(db, 'users', parentUid), patch);
    return {
      ok: true,
      message: 'Dados do encarregado atualizados.',
    };
  }

  if (path === '/api/v1/school/drivers' && method === 'POST') {
    const id = nextNumericId();
    const photoUrl = body.photoUrl !== undefined ? sanitizePhotoUrl(body.photoUrl) : null;
    const driver = {
      id,
      fullName: String(body.fullName ?? 'Novo Motorista').trim(),
      phone: String(body.phone ?? '+244 923 000 000').trim(),
      licenceCategory: String(body.licenceCategory ?? 'Pesados Profissional D').trim(),
      licenceNumber: String(body.licenceNumber ?? `LD-${id}-D`).trim(),
      licenceExpiry: String(body.licenceExpiry ?? '2028-12-31').trim(),
      employerType: 'school',
      employerSchoolId: Number(body.schoolId ?? user.schoolId ?? 1),
      verificationStatus: 'verified',
      availabilityStatus: ['in_service', 'available', 'off_duty'].includes(String(body.availabilityStatus))
        ? String(body.availabilityStatus)
        : 'available',
      ratingAvg: '5.0',
      tripsCompleted: 0,
      monthlyCompensationAoa: 33000,
      photoUrl,
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'drivers', String(id)), driver);
    return { driver, message: 'Motorista da escola registado com sucesso.' };
  }

  const schoolDriverStatusMatch = /^\/api\/v1\/school\/drivers\/(\d+)\/status$/.exec(path);
  if (schoolDriverStatusMatch && (method === 'PATCH' || method === 'POST' || method === 'PUT')) {
    const requested = String(body.status ?? 'active');
    const verificationStatus =
      requested === 'suspended' ? 'suspended' : requested === 'pending' ? 'pending' : 'verified';
    const patch: Record<string, unknown> = { verificationStatus };
    if (verificationStatus === 'suspended') {
      patch.availabilityStatus = 'off_duty';
    }
    await updateDoc(doc(db, 'drivers', schoolDriverStatusMatch[1]!), patch);
    return {
      ok: true,
      status: verificationStatus,
      message: verificationStatus === 'suspended' ? 'Motorista suspenso.' : 'Motorista reativado.',
    };
  }

  const schoolDriverLoginMatch = /^\/api\/v1\/school\/drivers\/(\d+)\/login$/.exec(path);
  if (schoolDriverLoginMatch && method === 'POST') {
    const rawUser = String(body.username ?? body.email ?? '').trim().toLowerCase();
    const email = rawUser.includes('@') ? rawUser : `${rawUser}@mobus.com`;
    await updateDoc(doc(db, 'drivers', schoolDriverLoginMatch[1]!), {
      email,
      loginActive: true,
    });
    return {
      ok: true,
      email,
      message: `Identificador de acesso guardado (${email}). Crie a palavra-passe na Consola Firebase (Authentication → Users) e atribua o papel "driver" com o driverId correspondente.`,
    };
  }

  const schoolDriverResetPwdMatch = /^\/api\/v1\/school\/drivers\/(\d+)\/reset-password$/.exec(path);
  if (schoolDriverResetPwdMatch && method === 'POST') {
    return {
      ok: true,
      message: 'Por segurança, redefina a palavra-passe do motorista na Consola Firebase (Authentication → Users). Nenhuma palavra-passe em texto simples é guardada na base de dados.',
    };
  }

  const schoolDriverMatch = /^\/api\/v1\/school\/drivers\/(\d+)$/.exec(path);
  if (schoolDriverMatch && (method === 'PATCH' || method === 'PUT')) {
    const drvIdStr = schoolDriverMatch[1]!;
    const patch: Record<string, unknown> = {};
    if (body.fullName !== undefined) patch.fullName = String(body.fullName).trim();
    if (body.phone !== undefined) patch.phone = String(body.phone).trim();
    if (body.licenceCategory !== undefined) patch.licenceCategory = String(body.licenceCategory).trim();
    if (body.licenceNumber !== undefined) patch.licenceNumber = String(body.licenceNumber).trim();
    if (body.licenceExpiry !== undefined) patch.licenceExpiry = String(body.licenceExpiry).trim();
    if (
      body.availabilityStatus !== undefined &&
      ['in_service', 'available', 'off_duty'].includes(String(body.availabilityStatus))
    ) {
      patch.availabilityStatus = String(body.availabilityStatus);
    }
    if (body.photoUrl !== undefined) {
      patch.photoUrl = sanitizePhotoUrl(body.photoUrl);
    }
    await updateDoc(doc(db, 'drivers', drvIdStr), patch);
    if (body.photoUrl !== undefined) {
      await syncDriverPhotoToStudentsAndTrips(
        Number(drvIdStr),
        patch.photoUrl as string | null,
        ADMIN_STAFF_ROLES.includes(user.primaryRole)
      );
    }
    return { ok: true, driver: patch, message: 'Motorista atualizado com sucesso.' };
  }

  if (path === '/api/v1/school/vehicles' && method === 'POST') {
    const id = nextNumericId();
    const vehicle = {
      id,
      fleetNumber: Number(body.fleetNumber ?? (10 + (id % 89))),
      plate: String(body.plate ?? `LD-${id % 99}-00-AA`).trim().toUpperCase(),
      ownershipType: 'school_owned',
      assignedSchoolId: Number(body.schoolId ?? user.schoolId ?? 1),
      assignedDriverId: body.assignedDriverId ? Number(body.assignedDriverId) : null,
      routeCode: body.routeCode ? String(body.routeCode).trim().toUpperCase() : 'ROTA-A',
      capacity: Math.max(1, Math.min(120, Number(body.capacity ?? 22))),
      status: String(body.status ?? 'available'),
      fuelPercent: 100,
      dnvtExpiry: String(body.dnvtExpiry ?? '2028-06-30'),
      dnvtStatus: String(body.dnvtStatus ?? 'valid'),
      insuranceProvider: String(body.insuranceProvider ?? 'ENSA Seguros de Angola'),
      insuranceStatus: String(body.insuranceStatus ?? 'valid'),
      verificationStatus: 'verified',
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'vehicles', String(id)), vehicle);
    return { vehicle, message: 'Viatura escolar registada com sucesso.' };
  }

  const schoolVehicleStatusMatch = /^\/api\/v1\/school\/vehicles\/(\d+)\/status$/.exec(path);
  if (schoolVehicleStatusMatch && (method === 'PATCH' || method === 'POST' || method === 'PUT')) {
    const requested = String(body.status ?? 'active');
    const nextStatus = requested === 'active'
      ? 'available'
      : ['available', 'assigned', 'on_trip', 'reserve', 'maintenance', 'out_of_service', 'suspended'].includes(requested)
        ? requested
        : 'available';
    await updateDoc(doc(db, 'vehicles', schoolVehicleStatusMatch[1]!), {
      status: nextStatus,
    });
    return {
      ok: true,
      status: nextStatus,
      message: nextStatus === 'suspended' ? 'Viatura suspensa.' : 'Estado da viatura atualizado.',
    };
  }

  const schoolVehicleMatch = /^\/api\/v1\/school\/vehicles\/(\d+)$/.exec(path);
  if (schoolVehicleMatch && (method === 'PATCH' || method === 'PUT')) {
    const patch: Record<string, unknown> = {};
    if (body.fleetNumber !== undefined && Number(body.fleetNumber) > 0) {
      patch.fleetNumber = Number(body.fleetNumber);
    }
    if (body.plate !== undefined) patch.plate = String(body.plate).trim().toUpperCase();
    if (body.capacity !== undefined) {
      patch.capacity = Math.max(1, Math.min(120, Number(body.capacity) || 22));
    }
    if (body.dnvtExpiry !== undefined) patch.dnvtExpiry = String(body.dnvtExpiry).trim();
    if (body.dnvtStatus !== undefined) patch.dnvtStatus = String(body.dnvtStatus).trim();
    if (body.insuranceProvider !== undefined) patch.insuranceProvider = String(body.insuranceProvider).trim();
    if (body.insuranceStatus !== undefined) patch.insuranceStatus = String(body.insuranceStatus).trim();
    if (body.assignedDriverId !== undefined) {
      patch.assignedDriverId = body.assignedDriverId ? Number(body.assignedDriverId) : null;
    }
    if (body.routeCode !== undefined) {
      patch.routeCode = body.routeCode ? String(body.routeCode).trim().toUpperCase() : null;
    }
    await updateDoc(doc(db, 'vehicles', schoolVehicleMatch[1]!), patch);
    return { ok: true, vehicle: patch, message: 'Viatura escolar atualizada com sucesso.' };
  }

  const schoolRouteAssignMatch = /^\/api\/v1\/school\/routes\/(\d+)\/assign$/.exec(path);
  if (schoolRouteAssignMatch && method === 'POST') {
    const routeId = schoolRouteAssignMatch[1]!;
    const vehicleId = Number(body.vehicleId ?? 0);
    if (!vehicleId) {
      throw new Error('Selecione uma viatura válida para atribuir à rota.');
    }
    const routeSnap = await getDoc(doc(db, 'routes', routeId));
    const routeData = routeSnap.exists() ? (routeSnap.data() as Record<string, unknown>) : null;
    const routeCode = String(routeData?.code ?? body.routeCode ?? `ROTA-${routeId}`);
    const routeName = String(routeData?.name ?? routeCode);
    await updateDoc(doc(db, 'vehicles', String(vehicleId)), {
      routeCode,
      routeName,
      assignedDriverId: body.driverId ? Number(body.driverId) : null,
      status: 'assigned',
    });
    try {
      const [vehSnap, drvSnap, routeStudentsSnap] = await Promise.all([
        getDoc(doc(db, 'vehicles', String(vehicleId))),
        body.driverId ? getDoc(doc(db, 'drivers', String(body.driverId))) : Promise.resolve(null),
        getDocs(query(collection(db, 'students'), where('routeCode', '==', routeCode), limit(100))),
      ]);
      const vehData = vehSnap.exists() ? (vehSnap.data() as Record<string, unknown>) : null;
      const drvData = drvSnap && drvSnap.exists() ? (drvSnap.data() as Record<string, unknown>) : null;
      const assignmentPatch: Record<string, unknown> = {
        assignedFleetNumber: vehData?.fleetNumber != null ? Number(vehData.fleetNumber) : null,
        assignedVehiclePlate: vehData?.plate != null ? String(vehData.plate) : null,
        assignedDriverName: drvData?.fullName != null ? String(drvData.fullName) : null,
        assignedDriverPhone: drvData?.phone != null ? String(drvData.phone) : null,
        assignedDriverPhotoUrl: drvData?.photoUrl != null ? String(drvData.photoUrl) : null,
      };
      await Promise.all(
        routeStudentsSnap.docs.map((sd) => updateDoc(doc(db, 'students', sd.id), assignmentPatch))
      );
    } catch {
      // Non-fatal denormalization sync
    }
    return {
      ok: true,
      message: `Viatura atribuída à rota ${routeCode}.`,
    };
  }

  if (path === '/api/v1/school/transport-change-requests' && method === 'POST') {
    const id = nextNumericId();
    const reqDoc = {
      id,
      schoolId: Number(body.schoolId ?? user.schoolId ?? 1),
      requestedByUid: user.uid,
      requestedByName: user.fullName,
      requestType: String(body.requestType ?? 'new_student'),
      title: String(body.title ?? 'Pedido de alteração').slice(0, 180),
      details: String(body.details ?? '').slice(0, 1000),
      status: 'pending',
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'transport_change_requests', String(id)), reqDoc);
    return { request: reqDoc, message: 'Pedido enviado à central de operações MôBus.' };
  }

  const schoolScheduleMatch = /^\/api\/v1\/school\/route-schedules\/(\d+)$/.exec(path);
  if (schoolScheduleMatch && method === 'DELETE') {
    await deleteDoc(doc(db, 'route_schedules', schoolScheduleMatch[1]!));
    return { ok: true, message: 'Escala removida.' };
  }
  if (schoolScheduleMatch && (method === 'PATCH' || method === 'PUT')) {
    const patch: Record<string, unknown> = { updatedAt: nowIso() };
    if (body.routeCode !== undefined) patch.routeCode = String(body.routeCode).trim();
    if (body.routeName !== undefined) patch.routeName = String(body.routeName).trim();
    if (body.vehicleId !== undefined) patch.vehicleId = body.vehicleId ? Number(body.vehicleId) : null;
    if (body.driverId !== undefined) patch.driverId = body.driverId ? Number(body.driverId) : null;
    if (body.daysOfWeek !== undefined) {
      patch.daysOfWeek = Array.isArray(body.daysOfWeek)
        ? body.daysOfWeek.map((d) => String(d).trim().toLowerCase()).filter(Boolean).join(',')
        : String(body.daysOfWeek).trim();
    }
    if (body.shiftType !== undefined) {
      patch.shiftType = String(body.shiftType) === 'afternoon' ? 'afternoon' : 'morning';
    }
    if (body.departureTime !== undefined) patch.departureTime = String(body.departureTime).trim();
    if (body.arrivalTime !== undefined) patch.arrivalTime = String(body.arrivalTime).trim();
    if (body.active !== undefined) patch.active = Boolean(body.active);
    if (body.notes !== undefined) patch.notes = body.notes ? String(body.notes).slice(0, 500) : null;
    await updateDoc(doc(db, 'route_schedules', schoolScheduleMatch[1]!), patch);
    return { ok: true, schedule: patch, message: 'Escala atualizada com sucesso.' };
  }

  if (path === '/api/v1/school/route-schedules' && method === 'POST') {
    const id = nextNumericId();
    const rawDays = Array.isArray(body.daysOfWeek)
      ? body.daysOfWeek.map((d) => String(d).trim().toLowerCase()).filter(Boolean).join(',')
      : String(body.daysOfWeek ?? 'mon,tue,wed,thu,fri');
    const sch = {
      id,
      schoolId: Number(body.schoolId ?? user.schoolId ?? 1),
      vehicleId: body.vehicleId ? Number(body.vehicleId) : null,
      driverId: body.driverId ? Number(body.driverId) : null,
      routeCode: String(body.routeCode ?? 'ROTA-A'),
      routeName: String(body.routeName ?? body.routeCode ?? 'ROTA-A'),
      daysOfWeek: rawDays || 'mon,tue,wed,thu,fri',
      shiftType: String(body.shiftType ?? 'morning') === 'afternoon' ? 'afternoon' : 'morning',
      departureTime: String(body.departureTime ?? '06:30'),
      arrivalTime: String(body.arrivalTime ?? '07:30'),
      active: body.active !== false,
      notes: body.notes ? String(body.notes).slice(0, 500) : null,
      createdByUid: user.uid,
      createdAt: nowIso(),
      updatedAt: nowIso(),
    };
    await setDoc(doc(db, 'route_schedules', String(id)), sch);
    return { schedule: sch, message: 'Escala recorrente criada com sucesso.' };
  }

  // ---- Admin Overview ----
  if (path === '/api/v1/admin/overview') {
    const t0 = Date.now();
    const [
      allSchools,
      allContracts,
      allRequests,
      allOwners,
      allVehicles,
      allDrivers,
      allStudents,
      allTrips,
      allIncidents,
      allInvoices,
      allPricing,
      allChangeRequests,
      allAuditLogs,
      allUsers,
      allAttendance,
      allSchedules,
      allRoutes,
    ] = await Promise.all([
      listCol<Record<string, unknown>>('schools', 50),
      listCol<Record<string, unknown>>('contracts', 50),
      listColOptional<Record<string, unknown>>('contract_requests', 50),
      listColOptional<Record<string, unknown>>('vehicle_owners', 50),
      listColOptional<Record<string, unknown>>('vehicles', 100),
      listColOptional<Record<string, unknown>>('drivers', 100),
      listColOptional<Record<string, unknown>>('students', 200),
      listColOptional<Record<string, unknown>>('trips', 50),
      listColOptional<Record<string, unknown>>('incidents', 100),
      listColOptional<Record<string, unknown>>('invoices', 100),
      listColOptional<Record<string, unknown>>('pricing_configs', 5),
      listColOptional<Record<string, unknown>>('transport_change_requests', 50),
      listColOptional<Record<string, unknown>>('audit_logs', 100),
      listColOptional<Record<string, unknown>>('users', 100),
      listColOptional<Record<string, unknown>>('attendance_events', 100),
      listColOptional<Record<string, unknown>>('route_schedules', 50),
      listColOptional<RouteDto>('routes', 30),
    ]);

    const schoolMap = new Map(allSchools.map((s) => [Number(s.id), s]));
    const driverMap = new Map(allDrivers.map((d) => [Number(d.id), d]));
    const ownerMap = new Map(allOwners.map((o) => [Number(o.id), o]));
    const visibility = getAdminOverviewVisibility(user.primaryRole);

    const enrichedContracts = allContracts.map((c) => ({
      ...c,
      schoolName: schoolMap.get(Number(c.schoolId))?.name ?? c.schoolName ?? 'Escola Parceira',
    }));
    const enrichedVehicles = allVehicles.map((v) => ({
      ...v,
      driverName: driverMap.get(Number(v.assignedDriverId))?.fullName ?? 'Sem motorista',
      ownerName: ownerMap.get(Number(v.ownerId))?.fullName ?? 'MôBus',
      schoolName: schoolMap.get(Number(v.assignedSchoolId))?.name ?? null,
    }));
    const enrichedChangeRequests = allChangeRequests.map((r) => ({
      ...r,
      schoolName: schoolMap.get(Number(r.schoolId))?.name ?? r.schoolName ?? 'Escola Parceira',
    }));
    const safeUsers = allUsers.map((u) => ({
      id: Number(u.numericId ?? 1),
      uid: String(u.uid),
      email: String(u.email),
      fullName: String(u.fullName),
      phone: u.phone ?? null,
      primaryRole: String(u.primaryRole),
      active: Boolean(u.active ?? true),
      schoolId: u.schoolId ?? null,
      driverId: u.driverId ?? null,
      ownerId: u.ownerId ?? null,
    }));
    const pendingRequestsCount = allRequests.filter(
      (r) => r.status === 'request_received' || r.status === 'under_review'
    ).length;

    const overviewSummary = computeOverviewSummary({
      scope: 'global',
      schoolId: null,
      visibility,
      dbReachable: true,
      dbLatencyMs: Math.max(1, Date.now() - t0),
      contracts: allContracts as never[],
      pendingContractRequestsCount: pendingRequestsCount,
      students: allStudents as never[],
      vehicles: allVehicles as never[],
      drivers: allDrivers as never[],
      trips: allTrips as never[],
      incidents: allIncidents as never[],
      invoices: visibility.canViewFinanceKpi ? (allInvoices as never[]) : [],
    });

    return {
      schools: allSchools,
      contracts: enrichedContracts,
      contractRequests: visibility.canViewContractsKpi ? allRequests : [],
      vehicleOwners: allOwners,
      vehicles: enrichedVehicles,
      drivers: allDrivers,
      students: allStudents,
      trips: allTrips,
      incidents: allIncidents,
      invoices: visibility.canViewFinanceKpi ? allInvoices : [],
      pricing: allPricing[0] ?? null,
      transportChangeRequests: enrichedChangeRequests,
      auditLogs: [...allAuditLogs].sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt))),
      staffUsers: safeUsers,
      attendanceEvents: [...allAttendance].sort((a, b) => String(b.occurredAt).localeCompare(String(a.occurredAt))),
      routeSchedules: allSchedules,
      routes: allRoutes.map(normalizeRouteDto),
      overviewSummary,
    };
  }

  // ---- Admin CRUD mutations ----
  const contractReqMatch = /^\/api\/v1\/admin\/contract-requests\/(\d+)$/.exec(path);
  if (contractReqMatch && (method === 'PATCH' || method === 'PUT')) {
    const reqId = contractReqMatch[1]!;
    await updateDoc(doc(db, 'contract_requests', reqId), {
      status: String(body.status ?? 'under_review'),
      reviewedByUid: user.uid,
    });
    return { ok: true };
  }

  if (path === '/api/v1/admin/contracts' && method === 'POST') {
    const id = nextNumericId();
    const docData = {
      id,
      contractNumber: String(body.contractNumber ?? `MB-2026-${String(id).slice(-3)}`),
      schoolId: Number(body.schoolId ?? 1),
      payerModel: String(body.payerModel ?? 'school'),
      pinPolicy: String(body.pinPolicy ?? 'both'),
      busesAllocated: Number(body.busesAllocated ?? 1),
      studentsCovered: Number(body.studentsCovered ?? 22),
      monthlyValueAoa: Number(body.monthlyValueAoa ?? 99000),
      shiftRegime: String(body.shiftRegime ?? 'both'),
      serviceModel: String(body.serviceModel ?? 'software'),
      status: String(body.status ?? 'active'),
      startDate: String(body.startDate ?? '2026-09-01'),
      endDate: String(body.endDate ?? '2027-07-31'),
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'contracts', String(id)), docData);
    await writeAudit(user, 'contract.created', 'contracts', id, `Contrato ${docData.contractNumber} criado.`);
    return { contract: docData, message: `Contrato ${docData.contractNumber} criado com sucesso.` };
  }

  if (path === '/api/v1/admin/vehicles' && method === 'POST') {
    const id = nextNumericId();
    const vehicle = {
      id,
      fleetNumber: Number(body.fleetNumber ?? (20 + (id % 79))),
      plate: String(body.plate ?? `LD-${id % 99}-11-MB`).trim().toUpperCase(),
      ownershipType: String(body.ownershipType ?? 'mobuss_owned'),
      ownerId: body.ownerId ? Number(body.ownerId) : 1,
      assignedDriverId: body.assignedDriverId ? Number(body.assignedDriverId) : null,
      assignedSchoolId: body.assignedSchoolId ? Number(body.assignedSchoolId) : 1,
      routeCode: body.routeCode ? String(body.routeCode).trim().toUpperCase() : null,
      capacity: Math.max(1, Math.min(120, Number(body.capacity ?? 22))),
      status: String(body.status ?? 'available'),
      fuelPercent: Number(body.fuelPercent ?? 90),
      dnvtExpiry: String(body.dnvtExpiry ?? '2028-01-31'),
      dnvtStatus: String(body.dnvtStatus ?? 'valid'),
      insuranceProvider: String(body.insuranceProvider ?? 'ENSA Seguros de Angola'),
      insuranceStatus: String(body.insuranceStatus ?? 'valid'),
      verificationStatus: 'verified',
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'vehicles', String(id)), vehicle);
    return { vehicle, message: `Viatura #${vehicle.fleetNumber} (${vehicle.plate}) registada.` };
  }

  const adminVehicleMatch = /^\/api\/v1\/admin\/vehicles\/(\d+)(?:\/assign)?$/.exec(path);
  if (adminVehicleMatch && (method === 'PATCH' || method === 'PUT' || method === 'POST')) {
    const vId = adminVehicleMatch[1]!;
    await updateDoc(doc(db, 'vehicles', vId), body);
    return { ok: true, message: 'Viatura atualizada com sucesso.' };
  }

  const adminDriverMatch = /^\/api\/v1\/admin\/drivers\/(\d+)$/.exec(path);
  if (adminDriverMatch && (method === 'PATCH' || method === 'PUT')) {
    const drvIdStr = adminDriverMatch[1]!;
    const patch: Record<string, unknown> = { ...body };
    if (body.photoUrl !== undefined) {
      patch.photoUrl = sanitizePhotoUrl(body.photoUrl);
    }
    await updateDoc(doc(db, 'drivers', drvIdStr), patch);
    if (body.photoUrl !== undefined) {
      await syncDriverPhotoToStudentsAndTrips(Number(drvIdStr), patch.photoUrl as string | null, true);
    }
    return { ok: true, message: 'Motorista atualizado com sucesso.' };
  }

  if (path === '/api/v1/admin/vehicle-owners' && method === 'POST') {
    const id = nextNumericId();
    const owner = {
      id,
      fullName: String(body.fullName ?? 'Proprietário Parceiro'),
      ownerType: String(body.ownerType ?? 'independent'),
      phone: String(body.phone ?? '+244 923 000 000'),
      email: body.email ? String(body.email) : null,
      settlementModel: String(body.settlementModel ?? 'monthly_fixed'),
      monthlySettlementAoa: Number(body.monthlySettlementAoa ?? 240000),
      verificationStatus: 'verified',
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'vehicle_owners', String(id)), owner);
    return { owner, message: 'Proprietário parceiro registado.' };
  }

  if (path === '/api/v1/admin/students' && method === 'POST') {
    const id = nextNumericId();
    const pin = generateFourDigitPin();
    const photoUrl = body.photoUrl !== undefined ? sanitizePhotoUrl(body.photoUrl) : null;
    const student = {
      id,
      fullName: String(body.fullName ?? 'Novo Aluno'),
      schoolId: Number(body.schoolId ?? 1),
      routeCode: String(body.routeCode ?? 'ROTA-A'),
      stopName: String(body.stopName ?? 'Mutamba'),
      stopIndex: Number(body.stopIndex ?? 0),
      shift: String(body.shift ?? 'both'),
      enrollmentStatus: 'active',
      currentJourneyState: 'expected',
      pinPolicy: String(body.pinPolicy ?? 'both'),
      guardianUid: user.uid,
      guardianName: String(body.guardianName ?? 'Encarregado'),
      guardianPhone: String(body.guardianPhone ?? '+244 923 000 000'),
      photoUrl,
      handoverPin: pin,
      handoverPinStatus: 'active',
      handoverPinMasked: '••••',
      handoverPinRotatedAt: nowIso(),
      createdAt: nowIso(),
    };
    await setDoc(doc(db, 'students', String(id)), student);
    return { student, initialPin: pin, message: `Aluno criado. PIN inicial: ${pin}` };
  }

  const adminStudentPinMatch = /^\/api\/v1\/admin\/students\/(\d+)\/reset-pin$/.exec(path);
  if (adminStudentPinMatch && method === 'POST') {
    const pin = generateFourDigitPin();
    await updateDoc(doc(db, 'students', adminStudentPinMatch[1]!), {
      handoverPin: pin,
      handoverPinStatus: 'active',
      handoverPinMasked: '••••',
      handoverPinRotatedAt: nowIso(),
    });
    return { pin, message: `PIN regenerado: ${pin}` };
  }

  const adminStudentMatch = /^\/api\/v1\/admin\/students\/(\d+)$/.exec(path);
  if (adminStudentMatch && (method === 'PATCH' || method === 'PUT')) {
    const patch: Record<string, unknown> = { ...body };
    if (body.photoUrl !== undefined) {
      patch.photoUrl = sanitizePhotoUrl(body.photoUrl);
    }
    await updateDoc(doc(db, 'students', adminStudentMatch[1]!), patch);
    return { ok: true, message: 'Aluno atualizado.' };
  }

  const adminIncidentMatch = /^\/api\/v1\/admin\/incidents\/(\d+)$/.exec(path);
  if (adminIncidentMatch && (method === 'PATCH' || method === 'PUT')) {
    await updateDoc(doc(db, 'incidents', adminIncidentMatch[1]!), {
      ...body,
      updatedAt: nowIso(),
    });
    emitTelemetryEvent('incident:updated', { id: Number(adminIncidentMatch[1]!), ...body });
    return { ok: true, message: 'Ocorrência atualizada.' };
  }

  const adminInvoiceMatch = /^\/api\/v1\/admin\/invoices\/(\d+)\/reconcile$/.exec(path);
  if (adminInvoiceMatch && method === 'POST') {
    await updateDoc(doc(db, 'invoices', adminInvoiceMatch[1]!), {
      status: 'confirmed',
      confirmedAt: nowIso(),
      providerReference: String(body.providerReference ?? `MCX-${Date.now()}`),
    });
    return { ok: true, message: 'Fatura reconciliada e confirmada.' };
  }

  if (path === '/api/v1/admin/pricing' && (method === 'PUT' || method === 'PATCH' || method === 'POST')) {
    const payload = {
      studentMonthlyFeeAoa: Number(body.studentMonthlyFeeAoa ?? 3000),
      driverMonthlyFeeAoa: Number(body.driverMonthlyFeeAoa ?? 33000),
      schoolBusSingleShiftAoa: Number(body.schoolBusSingleShiftAoa ?? 33000),
      schoolBusDoubleShiftAoa: Number(body.schoolBusDoubleShiftAoa ?? 33000),
      ivaPercent: Number(body.ivaPercent ?? 14),
      companyName: String(body.companyName ?? 'MôBus Angola Transporte Escolar Lda.'),
      companyNif: String(body.companyNif ?? '5417209418'),
      companyAddress: String(body.companyAddress ?? 'Av. Comandante Valódia, Luanda, Angola'),
      multicaixaEntityCode: String(body.multicaixaEntityCode ?? '00845'),
      updatedByUid: user.uid,
      updatedAt: nowIso(),
    };
    await setDoc(doc(db, 'pricing_configs', 'default'), payload, { merge: true });
    return { pricing: payload, message: 'Tabela de preços atualizada.' };
  }

  const adminTransportReqMatch = /^\/api\/v1\/admin\/transport-requests\/(\d+)$/.exec(path);
  if (adminTransportReqMatch && (method === 'PATCH' || method === 'PUT')) {
    await updateDoc(doc(db, 'transport_change_requests', adminTransportReqMatch[1]!), {
      ...body,
      reviewedByUid: user.uid,
    });
    return { ok: true, message: 'Pedido de transporte atualizado.' };
  }

  const adminScheduleMatch = /^\/api\/v1\/admin\/route-schedules\/(\d+)$/.exec(path);
  if (adminScheduleMatch && method === 'DELETE') {
    await deleteDoc(doc(db, 'route_schedules', adminScheduleMatch[1]!));
    return { ok: true, message: 'Escala de rota removida.' };
  }
  if (adminScheduleMatch && (method === 'PATCH' || method === 'PUT')) {
    const patch: Record<string, unknown> = { updatedAt: nowIso() };
    if (body.schoolId !== undefined) patch.schoolId = Number(body.schoolId);
    if (body.vehicleId !== undefined) patch.vehicleId = body.vehicleId ? Number(body.vehicleId) : null;
    if (body.driverId !== undefined) patch.driverId = body.driverId ? Number(body.driverId) : null;
    if (body.routeCode !== undefined) patch.routeCode = String(body.routeCode).trim().toUpperCase();
    if (body.routeName !== undefined) patch.routeName = String(body.routeName).trim();
    if (body.daysOfWeek !== undefined) {
      patch.daysOfWeek = Array.isArray(body.daysOfWeek)
        ? body.daysOfWeek.map((d) => String(d).trim().toLowerCase()).filter(Boolean).join(',')
        : String(body.daysOfWeek).trim();
    }
    if (body.shiftType !== undefined) {
      patch.shiftType = String(body.shiftType) === 'afternoon' ? 'afternoon' : 'morning';
    }
    if (body.departureTime !== undefined) patch.departureTime = String(body.departureTime).trim();
    if (body.arrivalTime !== undefined) patch.arrivalTime = String(body.arrivalTime).trim();
    if (body.active !== undefined) patch.active = Boolean(body.active);
    if (body.notes !== undefined) patch.notes = body.notes ? String(body.notes).slice(0, 500) : null;
    await updateDoc(doc(db, 'route_schedules', adminScheduleMatch[1]!), patch);
    return { ok: true, schedule: patch, message: 'Escala atualizada com sucesso.' };
  }
  if (path === '/api/v1/admin/route-schedules' && method === 'POST') {
    const id = nextNumericId();
    const rawDays = Array.isArray(body.daysOfWeek)
      ? body.daysOfWeek.map((d) => String(d).trim().toLowerCase()).filter(Boolean).join(',')
      : String(body.daysOfWeek ?? 'mon,tue,wed,thu,fri');
    const sch = {
      id,
      schoolId: Number(body.schoolId ?? 1),
      vehicleId: body.vehicleId ? Number(body.vehicleId) : null,
      driverId: body.driverId ? Number(body.driverId) : null,
      routeCode: String(body.routeCode ?? 'ROTA-A').trim().toUpperCase(),
      routeName: String(body.routeName ?? body.routeCode ?? 'Rota A').trim(),
      daysOfWeek: rawDays || 'mon,tue,wed,thu,fri',
      shiftType: String(body.shiftType ?? 'morning') === 'afternoon' ? 'afternoon' : 'morning',
      departureTime: String(body.departureTime ?? '06:30'),
      arrivalTime: String(body.arrivalTime ?? '07:30'),
      active: body.active !== false,
      notes: body.notes ? String(body.notes).slice(0, 500) : null,
      createdByUid: user.uid,
      createdAt: nowIso(),
      updatedAt: nowIso(),
    };
    await setDoc(doc(db, 'route_schedules', String(id)), sch);
    return { schedule: sch, message: 'Escala recorrente criada com sucesso.' };
  }

  const adminRouteReorderMatch = /^\/api\/v1\/admin\/routes\/(\d+)\/stops\/reorder$/.exec(path);
  if (adminRouteReorderMatch && (method === 'PUT' || method === 'POST' || method === 'PATCH')) {
    const routeRef = doc(db, 'routes', adminRouteReorderMatch[1]!);
    const snap = await getDoc(routeRef);
    if (!snap.exists()) throw new Error('Rota não encontrada.');
    const data = snap.data() as Record<string, unknown>;
    const existingStops = Array.isArray(data.stops) ? (data.stops as Record<string, unknown>[]) : [];
    const order = Array.isArray(body.stopIds) ? body.stopIds.map((x) => Number(x)) : [];
    const map = new Map(existingStops.map((s) => [Number(s.id), s]));
    const nextStops = order
      .map((sid) => map.get(sid))
      .filter((s): s is Record<string, unknown> => Boolean(s));
    for (const s of existingStops) {
      if (!order.includes(Number(s.id))) nextStops.push(s);
    }
    const indexed = nextStops.map((s, idx) => ({ ...s, position: idx }));
    await updateDoc(routeRef, { stops: indexed, updatedAt: nowIso() });
    return { ok: true, message: 'Ordem das paragens atualizada.' };
  }

  const adminRouteStopMatch = /^\/api\/v1\/admin\/routes\/(\d+)\/stops\/(\d+)$/.exec(path);
  if (adminRouteStopMatch && method === 'DELETE') {
    const routeRef = doc(db, 'routes', adminRouteStopMatch[1]!);
    const stopId = Number(adminRouteStopMatch[2]!);
    const snap = await getDoc(routeRef);
    if (!snap.exists()) throw new Error('Rota não encontrada.');
    const data = snap.data() as Record<string, unknown>;
    const existingStops = Array.isArray(data.stops) ? (data.stops as Record<string, unknown>[]) : [];
    const nextStops = existingStops
      .filter((s) => Number(s.id) !== stopId)
      .map((s, idx) => ({ ...s, position: idx }));
    await updateDoc(routeRef, { stops: nextStops, updatedAt: nowIso() });
    return { ok: true, message: 'Paragem removida.' };
  }
  if (adminRouteStopMatch && (method === 'PATCH' || method === 'PUT')) {
    const routeRef = doc(db, 'routes', adminRouteStopMatch[1]!);
    const stopId = Number(adminRouteStopMatch[2]!);
    const snap = await getDoc(routeRef);
    if (!snap.exists()) throw new Error('Rota não encontrada.');
    const data = snap.data() as Record<string, unknown>;
    const existingStops = Array.isArray(data.stops) ? (data.stops as Record<string, unknown>[]) : [];
    const nextStops = existingStops.map((s) =>
      Number(s.id) === stopId
        ? {
            ...s,
            name: body.name !== undefined ? String(body.name).trim() : s.name,
            latitude: body.latitude !== undefined ? Number(Number(body.latitude).toFixed(6)) : s.latitude,
            longitude: body.longitude !== undefined ? Number(Number(body.longitude).toFixed(6)) : s.longitude,
            scheduledTime: body.scheduledTime !== undefined ? String(body.scheduledTime).trim() : s.scheduledTime,
            geofenceRadiusM: body.geofenceRadiusM !== undefined ? Number(body.geofenceRadiusM) : s.geofenceRadiusM,
          }
        : s
    );
    await updateDoc(routeRef, { stops: nextStops, updatedAt: nowIso() });
    return { ok: true, message: 'Paragem atualizada.' };
  }

  const adminRouteStopsAddMatch = /^\/api\/v1\/admin\/routes\/(\d+)\/stops$/.exec(path);
  if (adminRouteStopsAddMatch && method === 'POST') {
    const routeIdNum = Number(adminRouteStopsAddMatch[1]!);
    const routeRef = doc(db, 'routes', String(routeIdNum));
    const snap = await getDoc(routeRef);
    if (!snap.exists()) throw new Error('Rota não encontrada.');
    const data = snap.data() as Record<string, unknown>;
    const existingStops = Array.isArray(data.stops) ? (data.stops as Record<string, unknown>[]) : [];
    const lat = Number(Number(body.latitude ?? -8.8383).toFixed(6));
    const lng = Number(Number(body.longitude ?? 13.2344).toFixed(6));
    const newStop = {
      id: nextNumericId(),
      routeId: routeIdNum,
      position: existingStops.length,
      name: String(body.name ?? 'Nova Paragem').trim(),
      latitude: lat,
      longitude: lng,
      scheduledTime: String(body.scheduledTime ?? '07:00').trim(),
      geofenceRadiusM: Number(body.geofenceRadiusM ?? 500),
    };
    const nextStops = [...existingStops, newStop].slice(0, 50);
    const patch: Record<string, unknown> = { stops: nextStops, updatedAt: nowIso() };
    if (body.appendToPath) {
      const nextPath = [...toFirestorePathCoords(data.pathCoordinates), { lat, lng }].slice(0, 200);
      patch.pathCoordinates = nextPath;
    }
    await updateDoc(routeRef, patch);
    return { ok: true, stop: newStop, message: `Paragem "${newStop.name}" adicionada.` };
  }

  const adminRouteMatch = /^\/api\/v1\/admin\/routes\/(\d+)$/.exec(path);
  if (adminRouteMatch && method === 'DELETE') {
    await deleteDoc(doc(db, 'routes', adminRouteMatch[1]!));
    return { ok: true, message: 'Rota removida.' };
  }
  if (adminRouteMatch && (method === 'PATCH' || method === 'PUT')) {
    const routeRef = doc(db, 'routes', adminRouteMatch[1]!);
    const patch: Record<string, unknown> = { updatedAt: nowIso() };
    if (body.code !== undefined) patch.code = String(body.code).trim().toUpperCase();
    if (body.name !== undefined) patch.name = String(body.name).trim();
    if (body.corridor !== undefined) patch.corridor = body.corridor ? String(body.corridor).trim() : null;
    if (body.schoolId !== undefined) patch.schoolId = body.schoolId ? Number(body.schoolId) : null;
    if (body.active !== undefined) patch.active = Boolean(body.active);
    if (body.pathCoordinates !== undefined) {
      patch.pathCoordinates = toFirestorePathCoords(body.pathCoordinates);
    }
    await updateDoc(routeRef, patch);
    const snap = await getDoc(routeRef);
    const updatedRoute = snap.exists() ? normalizeRouteDto(snap.data() as RouteDto) : undefined;
    return { ok: true, route: updatedRoute, message: 'Rota atualizada com sucesso.' };
  }

  if (path === '/api/v1/admin/routes' && method === 'POST') {
    const id = nextNumericId();
    const pathCoords = toFirestorePathCoords(body.pathCoordinates);
    const routeDoc = {
      id,
      code: String(body.code ?? `ROTA-${id}`).trim().toUpperCase(),
      name: String(body.name ?? 'Nova Rota').trim(),
      corridor: body.corridor ? String(body.corridor).trim() : null,
      schoolId: body.schoolId ? Number(body.schoolId) : 1,
      active: body.active !== false,
      pathCoordinates: pathCoords,
      stops: Array.isArray(body.stops) ? body.stops : [],
      createdAt: nowIso(),
      updatedAt: nowIso(),
    };
    await setDoc(doc(db, 'routes', String(id)), routeDoc);
    return {
      route: normalizeRouteDto(routeDoc as unknown as RouteDto),
      message: `Rota ${routeDoc.code} criada com sucesso.`,
    };
  }

  if (path === '/api/v1/admin/system/users' && method === 'POST') {
    const fullName = String(body.fullName ?? '').trim();
    const email = String(body.email ?? '').trim().toLowerCase();
    const phone = String(body.phone ?? '+244 923 000 000').trim();
    const password = String(body.password ?? '').trim();
    const primaryRole = String(body.primaryRole ?? 'parent_guardian');
    const schoolId = body.schoolId ? Number(body.schoolId) : null;
    if (!fullName || !email || !email.includes('@')) {
      throw new Error('Preencha nome completo e e-mail válido.');
    }
    if (password.length < 6) {
      throw new Error('A palavra-passe deve ter pelo menos 6 caracteres.');
    }
    const { uid: newUid } = await createAuthAccountWithoutSignOut(email, password);
    const numericId = nextNumericId();
    const iso = nowIso();
    const userDoc = {
      uid: newUid,
      numericId,
      email,
      fullName,
      phone,
      primaryRole,
      active: true,
      schoolId,
      createdAt: iso,
      updatedAt: iso,
    };
    await setDoc(doc(db, 'users', newUid), userDoc);
    if (primaryRole === 'parent_guardian' && body.studentId) {
      await updateDoc(doc(db, 'students', String(body.studentId)), {
        guardianUid: newUid,
        guardianName: fullName,
        guardianPhone: phone,
        guardianEmail: email,
      });
    }
    await writeAudit(user, 'user.created', 'users', newUid, `Conta ${primaryRole} criada: ${email}.`);
    return {
      user: userDoc,
      message: `Conta criada com sucesso para ${fullName} (${email}).`,
    };
  }

  const adminUserStatusMatch = /^\/api\/v1\/admin\/system\/users\/([^/]+)\/status$/.exec(path);
  if (adminUserStatusMatch && (method === 'PATCH' || method === 'PUT')) {
    const rawId = adminUserStatusMatch[1]!;
    let targetUid = rawId;
    if (/^\d+$/.test(rawId)) {
      const qSnap = await getDocs(
        query(collection(db, 'users'), where('numericId', '==', Number(rawId)), limit(1))
      );
      if (!qSnap.empty) {
        targetUid = qSnap.docs[0]!.id;
      }
    }
    const nextActive = Boolean(body.active);
    await updateDoc(doc(db, 'users', targetUid), {
      active: nextActive,
      updatedAt: nowIso(),
    });
    await writeAudit(
      user,
      nextActive ? 'user.reactivated' : 'user.suspended',
      'users',
      targetUid,
      nextActive ? `Conta reativada (${targetUid}).` : `Conta suspensa (${targetUid}).`
    );
    return {
      ok: true,
      message: nextActive ? 'Conta reativada com sucesso.' : 'Conta suspensa com sucesso.',
    };
  }

  const adminUserRoleMatch = /^\/api\/v1\/admin\/system\/users\/([^/]+)\/role$/.exec(path);
  if (adminUserRoleMatch && (method === 'PATCH' || method === 'PUT')) {
    const uid = adminUserRoleMatch[1]!;
    await updateDoc(doc(db, 'users', uid), {
      primaryRole: String(body.primaryRole ?? body.role ?? 'parent_guardian'),
      updatedAt: nowIso(),
    });
    return { ok: true, message: 'Papel do utilizador atualizado.' };
  }

  // ---- Simulation ----
  if (path === '/api/v1/simulation/status') {
    return { simulation: getSimStatusPayload(), connectedClients: 1 };
  }
  if (path === '/api/v1/simulation/start' && method === 'POST') {
    if (body.routeCode) simState.routeCode = String(body.routeCode).toUpperCase();
    simState.running = true;
    if (simState.intervalId) clearInterval(simState.intervalId);
    simState.intervalId = setInterval(() => {
      void advanceSimulationStep(0.05, true);
    }, simState.speedMs);
    const status = await advanceSimulationStep(0.03, true);
    return { simulation: status, connectedClients: 1 };
  }
  if (path === '/api/v1/simulation/pause' && method === 'POST') {
    simState.running = false;
    if (simState.intervalId) {
      clearInterval(simState.intervalId);
      simState.intervalId = null;
    }
    emitTelemetryEvent('simulation:status', getSimStatusPayload());
    return { simulation: getSimStatusPayload(), connectedClients: 1 };
  }
  if (path === '/api/v1/simulation/step' && method === 'POST') {
    const delta = Number(body.delta ?? 0.08);
    const status = await advanceSimulationStep(delta, true);
    return { simulation: status, connectedClients: 1 };
  }
  if (path === '/api/v1/simulation/reset' && method === 'POST') {
    if (body.routeCode) simState.routeCode = String(body.routeCode).toUpperCase();
    simState.progressT = 0;
    const status = await advanceSimulationStep(0, true);
    return { simulation: status, connectedClients: 1 };
  }

  return { ok: true, handledBy: 'firestore' };
}

// ============================================================================
// CLIENT-SIDE CSV EXPORT (replaces /api/v1/*/reports/*)
// ============================================================================

export async function exportFirestoreReportCsv(
  reportPath: string,
  reportQuery?: { from?: string; to?: string; schoolId?: number | string | null }
): Promise<string> {
  const colName = reportPath.includes('attendance')
    ? 'attendance_events'
    : reportPath.includes('trips')
    ? 'trips'
    : reportPath.includes('vehicles')
    ? 'vehicles'
    : reportPath.includes('drivers')
    ? 'drivers'
    : reportPath.includes('incidents')
    ? 'incidents'
    : reportPath.includes('invoices') || reportPath.includes('finance')
    ? 'invoices'
    : reportPath.includes('contracts')
    ? 'contracts'
    : 'students';

  let rows = await listColOptional<Record<string, unknown>>(colName, 200);
  const schoolIdNum = reportQuery?.schoolId ? Number(reportQuery.schoolId) : null;
  if (schoolIdNum && Number.isFinite(schoolIdNum)) {
    rows = rows.filter((r) => {
      const sid = r.schoolId ?? r.assignedSchoolId ?? r.employerSchoolId;
      return sid === undefined || sid === null || Number(sid) === schoolIdNum;
    });
  }
  const from = reportQuery?.from?.trim();
  const to = reportQuery?.to?.trim();
  if (from || to) {
    rows = rows.filter((r) => {
      const ts = String(r.occurredAt ?? r.serviceDate ?? r.createdAt ?? '').slice(0, 10);
      if (!ts) return true;
      if (from && ts < from) return false;
      if (to && ts > to) return false;
      return true;
    });
  }

  if (rows.length === 0) return '\uFEFFSem dados\n';
  const keys = Object.keys(rows[0]!).filter((k) => k !== '_docId' && typeof rows[0]![k] !== 'object');
  const lines = [
    keys.join(','),
    ...rows.map((r) =>
      keys.map((k) => `"${String(r[k] ?? '').replaceAll('"', '""')}"`).join(',')
    ),
  ];
  return '\uFEFF' + lines.join('\n');
}
