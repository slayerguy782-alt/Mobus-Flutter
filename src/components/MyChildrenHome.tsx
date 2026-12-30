import { useRef, useState } from 'react';
import {
  ArrowLeft,
  Bus,
  Camera,
  Check,
  CheckCircle2,
  Crosshair,
  Home,
  KeyRound,
  MapPin,
  MessageSquare,
  MoreHorizontal,
  Navigation,
  Phone,
  School,
  Share2,
  UserRound,
  Wifi,
  WifiOff,
} from 'lucide-react';
import { LuandaMap } from '@/components/LuandaMap';
import {
  computeRemainingStopsEta,
  estimateRouteProgressFromPath,
  resolveRouteByCode,
  type RouteDto,
} from '@/lib/luanda-geofence';

export interface MyChildStudent {
  id: number;
  fullName: string;
  schoolName: string;
  routeCode: string;
  stopName: string;
  currentJourneyState: string;
  pinPolicy: string;
  photoUrl?: string | null;
  assignedDriverName?: string | null;
  assignedDriverPhone?: string | null;
  assignedDriverPhotoUrl?: string | null;
  assignedFleetNumber?: number | null;
  assignedVehiclePlate?: string | null;
  route?: RouteDto | null;
  handoverCredential: {
    maskedDisplay: string;
    status: string;
    expiresAt: string;
    tripScope: string;
    lockedUntil: string | null;
  } | null;
  activeTrip: {
    id: number;
    tripCode: string;
    routeName: string;
    legType: string;
    state: string;
    gpsStatus: string;
    lastLat: string | null;
    lastLng: string | null;
    lastLocationAt: string | null;
    delayReason?: string | null;
    delayNote?: string | null;
    delayReportedAt?: string | null;
    vehiclePlate: string | null;
    fleetNumber: number | null;
    driverName: string | null;
    driverPhone?: string | null;
    driverPhotoUrl?: string | null;
  } | null;
}

interface LiveRouteProgressEntry {
  progress: number;
  nearestStopName?: string;
  etaMinutes?: number;
  lat?: number;
  lng?: number;
  updatedAt?: string;
}

interface MyChildrenHomeProps {
  students: MyChildStudent[];
  routes: RouteDto[];
  liveRouteProgress: Record<string, LiveRouteProgressEntry>;
  selectedStudentId: number | null;
  trackingStudentId: number | null;
  revealedPin: string | null;
  onSelectStudent: (id: number) => void;
  onTrackStudent: (id: number) => void;
  onBackFromTracking: () => void;
  onRotatePin: (studentId: number) => Promise<void> | void;
  onUploadPhoto: (studentId: number, photoUrl: string) => Promise<void>;
}

const JOURNEY_LABELS: Record<string, string> = {
  expected: 'A aguardar embarque',
  present: 'Presente na paragem',
  absent: 'Ausência registada',
  boarded: 'A bordo do autocarro',
  in_transit: 'Em trânsito',
  at_destination: 'Chegou ao destino',
  handover_pending: 'A aguardar entrega (PIN)',
  handed_over: 'Entregue com segurança',
  verification_failed: 'Falha na validação PIN',
};

function getInitials(name: string): string {
  const parts = name.trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) return 'MB';
  if (parts.length === 1) return parts[0]!.slice(0, 2).toUpperCase();
  return `${parts[0]![0] ?? ''}${parts[parts.length - 1]![0] ?? ''}`.toUpperCase();
}

function getJourneyStage(state: string): {
  step: 0 | 1 | 2 | 3;
  barPct: number;
  toneClass: string;
} {
  switch (state) {
    case 'boarded':
    case 'in_transit':
      return { step: 2, barPct: 58, toneClass: 'text-emerald-300' };
    case 'at_destination':
    case 'handover_pending':
      return { step: 3, barPct: 88, toneClass: 'text-[#e11d2e]' };
    case 'handed_over':
      return { step: 3, barPct: 100, toneClass: 'text-emerald-300' };
    case 'absent':
      return { step: 0, barPct: 0, toneClass: 'text-amber-300' };
    case 'present':
      return { step: 1, barPct: 22, toneClass: 'text-amber-300' };
    default:
      return { step: 1, barPct: 16, toneClass: 'text-slide-dim' };
  }
}

function formatTimeShort(iso?: string | null): string | null {
  if (!iso) return null;
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return null;
  return d.toLocaleTimeString('pt-AO', { hour: '2-digit', minute: '2-digit' });
}

async function compressAvatarFile(file: File): Promise<string> {
  const dataUrl = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result ?? ''));
    reader.onerror = () => reject(new Error('Não foi possível ler a imagem selecionada.'));
    reader.readAsDataURL(file);
  });

  const img = await new Promise<HTMLImageElement>((resolve, reject) => {
    const el = new Image();
    el.onload = () => resolve(el);
    el.onerror = () => reject(new Error('Formato de imagem inválido.'));
    el.src = dataUrl;
  });

  const size = 160;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Falha ao processar a fotografia.');

  const scale = Math.max(size / img.width, size / img.height);
  const drawW = img.width * scale;
  const drawH = img.height * scale;
  ctx.drawImage(img, (size - drawW) / 2, (size - drawH) / 2, drawW, drawH);

  let quality = 0.72;
  let result = canvas.toDataURL('image/jpeg', quality);
  while (result.length > 36000 && quality > 0.35) {
    quality -= 0.1;
    result = canvas.toDataURL('image/jpeg', quality);
  }
  return result;
}

export function MyChildrenHome({
  students,
  routes,
  liveRouteProgress,
  selectedStudentId,
  trackingStudentId,
  revealedPin,
  onSelectStudent,
  onTrackStudent,
  onBackFromTracking,
  onRotatePin,
  onUploadPhoto,
}: MyChildrenHomeProps) {
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const [uploadTargetId, setUploadTargetId] = useState<number | null>(null);
  const [uploadingId, setUploadingId] = useState<number | null>(null);
  const [uploadError, setUploadError] = useState<string | null>(null);
  const [trackingExpanded, setTrackingExpanded] = useState(false);
  const [messageOpen, setMessageOpen] = useState(false);
  const [shareFeedback, setShareFeedback] = useState<string | null>(null);

  const trackedKid =
    trackingStudentId != null
      ? students.find((s) => s.id === trackingStudentId) ?? null
      : null;

  async function handleFileChange(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file || uploadTargetId == null) return;
    setUploadError(null);
    setUploadingId(uploadTargetId);
    try {
      const compressed = await compressAvatarFile(file);
      await onUploadPhoto(uploadTargetId, compressed);
    } catch (err) {
      setUploadError(err instanceof Error ? err.message : 'Erro ao carregar fotografia.');
    } finally {
      setUploadingId(null);
      setUploadTargetId(null);
    }
  }

  function triggerPhotoPicker(studentId: number) {
    setUploadTargetId(studentId);
    fileInputRef.current?.click();
  }

  if (trackedKid) {
    const routeCfg = trackedKid.route ?? resolveRouteByCode(routes, trackedKid.routeCode);
    const wsLive = liveRouteProgress[trackedKid.routeCode];
    const dbLat = trackedKid.activeTrip?.lastLat ? Number(trackedKid.activeTrip.lastLat) : null;
    const dbLng = trackedKid.activeTrip?.lastLng ? Number(trackedKid.activeTrip.lastLng) : null;
    const progress =
      wsLive?.progress ??
      (dbLat && dbLng && routeCfg
        ? estimateRouteProgressFromPath(routeCfg.pathCoordinates, dbLat, dbLng)
        : 0.05);

    const realLat =
      wsLive?.lat != null && Number.isFinite(wsLive.lat)
        ? wsLive.lat
        : trackedKid.activeTrip?.lastLat != null
          ? Number(trackedKid.activeTrip.lastLat)
          : NaN;
    const realLng =
      wsLive?.lng != null && Number.isFinite(wsLive.lng)
        ? wsLive.lng
        : trackedKid.activeTrip?.lastLng != null
          ? Number(trackedKid.activeTrip.lastLng)
          : NaN;
    const hasRecentGps =
      Number.isFinite(realLat) &&
      Number.isFinite(realLng) &&
      (wsLive?.lat != null || trackedKid.activeTrip?.gpsStatus === 'live');
    const isDelayed =
      trackedKid.activeTrip &&
      trackedKid.activeTrip.state !== 'completed' &&
      trackedKid.activeTrip.state !== 'cancelled' &&
      (trackedKid.activeTrip.state === 'delayed' || Boolean(trackedKid.activeTrip.delayReason));
    const eta =
      hasRecentGps && routeCfg
        ? computeRemainingStopsEta(routeCfg.stops, routeCfg.pathCoordinates, realLat, realLng, {
            targetStopName: trackedKid.stopName,
            destinationIsFinalStop:
              trackedKid.currentJourneyState === 'boarded' ||
              trackedKid.currentJourneyState === 'in_transit',
            delayed: Boolean(isDelayed),
          })
        : null;

    const driverName = trackedKid.activeTrip?.driverName ?? trackedKid.assignedDriverName ?? null;
    const driverPhone = trackedKid.activeTrip?.driverPhone ?? trackedKid.assignedDriverPhone ?? null;
    const driverPhoto = trackedKid.activeTrip?.driverPhotoUrl ?? trackedKid.assignedDriverPhotoUrl ?? null;
    const fleetNumber = trackedKid.activeTrip?.fleetNumber ?? trackedKid.assignedFleetNumber ?? null;
    const vehiclePlate = trackedKid.activeTrip?.vehiclePlate ?? trackedKid.assignedVehiclePlate ?? null;
    const telHref = driverPhone ? `tel:${driverPhone.replace(/\s+/g, '')}` : null;
    const journeyLabel = JOURNEY_LABELS[trackedKid.currentJourneyState] ?? trackedKid.currentJourneyState;
    const stage = getJourneyStage(trackedKid.currentJourneyState);
    const startedLabel = formatTimeShort(trackedKid.activeTrip?.lastLocationAt) ?? '06:30';
    const nextStopLabel = wsLive?.nearestStopName ?? trackedKid.stopName;
    const lastUpdatedShort = formatTimeShort(trackedKid.activeTrip?.lastLocationAt);
    const summaryStep =
      trackedKid.currentJourneyState === 'handed_over' ||
      trackedKid.currentJourneyState === 'at_destination' ||
      trackedKid.currentJourneyState === 'handover_pending'
        ? 4
        : trackedKid.currentJourneyState === 'boarded' ||
            trackedKid.currentJourneyState === 'in_transit'
          ? 3
          : trackedKid.currentJourneyState === 'present' ||
              (hasRecentGps && trackedKid.currentJourneyState !== 'absent')
            ? 2
            : 1;
    const summaryHeadline =
      trackedKid.currentJourneyState === 'absent'
        ? 'Ausência registada'
        : trackedKid.currentJourneyState === 'handed_over'
          ? 'Entregue em segurança'
          : !hasRecentGps
            ? 'Localização indisponível'
            : trackedKid.currentJourneyState === 'at_destination' ||
                trackedKid.currentJourneyState === 'handover_pending'
              ? 'Chegou à escola'
              : trackedKid.currentJourneyState === 'boarded' ||
                  trackedKid.currentJourneyState === 'in_transit'
                ? 'A bordo do autocarro'
                : eta
                  ? `Chega em ${eta.etaMinutes} min`
                  : 'Em rota';
    const displayedPin =
      selectedStudentId === trackedKid.id && revealedPin
        ? revealedPin
        : trackedKid.handoverCredential?.maskedDisplay ?? '••••';
    const busSummaryLabel =
      fleetNumber != null
        ? `Autocarro ${fleetNumber}${vehiclePlate ? ` · ${vehiclePlate}` : ''}`
        : `${trackedKid.routeCode}${vehiclePlate ? ` · ${vehiclePlate}` : ''}`;

    const kidFullName = trackedKid.fullName;
    const kidRouteCode = trackedKid.routeCode;
    const kidStopName = trackedKid.stopName;

    async function handleShareTrip() {
      const text = [
        `MôBus · ${kidFullName} (${kidRouteCode})`,
        `Estado: ${summaryHeadline}`,
        `Paragem: ${kidStopName}`,
        `Motorista: ${driverName || 'Por atribuir'}`,
        `Viatura: ${busSummaryLabel}`,
      ].join('\n');
      try {
        if (typeof navigator !== 'undefined' && navigator.share) {
          await navigator.share({ title: `MôBus · ${kidFullName}`, text });
          setShareFeedback('Viagem partilhada');
        } else if (typeof navigator !== 'undefined' && navigator.clipboard) {
          await navigator.clipboard.writeText(text);
          setShareFeedback('Resumo copiado');
        } else {
          setShareFeedback('Pronto para partilhar');
        }
      } catch {
        setShareFeedback(null);
        return;
      }
      window.setTimeout(() => setShareFeedback(null), 2200);
    }

    function handleQuickSms(preset: string) {
      const body = `${kidFullName} (${kidStopName}): ${preset}`;
      if (driverPhone && typeof window !== 'undefined') {
        const cleanPhone = driverPhone.replace(/\s+/g, '');
        window.location.href = `sms:${cleanPhone}?body=${encodeURIComponent(body)}`;
        setShareFeedback('SMS aberto');
        window.setTimeout(() => setShareFeedback(null), 2200);
      } else if (typeof navigator !== 'undefined' && navigator.clipboard) {
        void navigator.clipboard.writeText(body);
        setShareFeedback('Mensagem copiada');
        window.setTimeout(() => setShareFeedback(null), 2200);
      }
      setMessageOpen(false);
    }

    return (
      <div className="relative rounded-2xl overflow-hidden border border-white/15 bg-[#f4f5f7] shadow-2xl shadow-black/40 h-[78dvh] min-h-[520px] max-h-[680px] flex flex-col">
        {/* Full-bleed Live Route Map */}
        <div className="absolute inset-0 z-0">
          <LuandaMap
            route={routeCfg}
            routeCode={trackedKid.routeCode}
            progress={progress}
            showBusMarker
            className="h-full w-full rounded-none"
          />
        </div>

        {/* Top dark-green translucent ETA status banner */}
        <div className="relative z-10 shrink-0 bg-emerald-950/88 backdrop-blur-md text-white px-3.5 py-2.5 flex items-center justify-between gap-3 border-b border-white/15">
          <div className="flex items-center gap-2 shrink-0">
            <button
              type="button"
              onClick={() => {
                setTrackingExpanded(false);
                setMessageOpen(false);
                onBackFromTracking();
              }}
              className="w-8 h-8 rounded-full bg-white/10 hover:bg-white/20 grid place-items-center text-white cursor-pointer transition"
              title="Voltar aos Meus Educandos"
            >
              <ArrowLeft className="w-4 h-4" />
            </button>
            <div className="w-8 h-8 rounded-lg bg-white/10 grid place-items-center text-emerald-300">
              <Bus className="w-4 h-4" />
            </div>
          </div>

          <div className="text-center min-w-0 flex-1">
            <div className="text-sm font-black tracking-tight leading-tight truncate">
              {eta
                ? `ETA ${eta.etaMinutes} min · ${routeCfg?.code ?? trackedKid.routeCode}`
                : hasRecentGps
                  ? `Em rota · ${trackedKid.routeCode}`
                  : `${trackedKid.routeCode} · A aguardar GPS`}
            </div>
            <div className="text-[11px] text-emerald-200/90 truncate flex items-center justify-center gap-1.5 mt-0.5">
              {hasRecentGps ? (
                <Wifi className="w-3 h-3 text-emerald-300 shrink-0" />
              ) : (
                <WifiOff className="w-3 h-3 text-amber-300 shrink-0" />
              )}
              <span className="truncate">
                {nextStopLabel}
                {lastUpdatedShort ? ` · ${lastUpdatedShort}` : ''}
              </span>
            </div>
          </div>

          <div className="w-8 h-8 rounded-lg bg-white/10 grid place-items-center text-white shrink-0" title={trackedKid.schoolName}>
            <School className="w-4 h-4" />
          </div>
        </div>

        {/* Delay alert chip under top banner */}
        {isDelayed && (
          <div className="relative z-10 mx-3 mt-2 rounded-xl bg-amber-950/90 backdrop-blur-md border border-amber-400/50 px-3 py-2 text-[11px] text-amber-100 font-bold shadow-lg">
            {eta
              ? `Atraso: ${trackedKid.activeTrip?.delayReason || 'trânsito'}. Nova previsão: ${eta.arrivalHHMM}`
              : `Atraso: ${trackedKid.activeTrip?.delayReason || 'trânsito'}. Sem previsão sem GPS recente.`}
          </div>
        )}

        {/* Right-edge floating action buttons (Locate, Home, Alert, More) */}
        <div className="relative z-10 shrink-0 ml-auto mt-auto mb-3 mr-3 flex flex-col gap-2">
          <button
            type="button"
            onClick={() => setTrackingExpanded(false)}
            className="w-10 h-10 rounded-full bg-white text-zinc-800 shadow-lg border border-zinc-200 grid place-items-center hover:bg-zinc-50 cursor-pointer transition"
            title="Focar no autocarro"
          >
            <Crosshair className="w-4 h-4" />
          </button>
          <button
            type="button"
            onClick={() => {
              setTrackingExpanded(false);
              setMessageOpen(false);
              onBackFromTracking();
            }}
            className="w-10 h-10 rounded-full bg-white text-zinc-800 shadow-lg border border-zinc-200 grid place-items-center hover:bg-zinc-50 cursor-pointer transition"
            title="Voltar aos Meus Educandos"
          >
            <Home className="w-4 h-4" />
          </button>
          <button
            type="button"
            onClick={() =>
              setTrackingExpanded((v) => {
                if (v) setMessageOpen(false);
                return !v;
              })
            }
            className={`w-10 h-10 rounded-full shadow-lg border grid place-items-center cursor-pointer transition ${
              trackingExpanded
                ? 'bg-emerald-600 text-white border-emerald-700'
                : 'bg-white text-zinc-800 border-zinc-200 hover:bg-zinc-50'
            }`}
            title="Resumo rápido da viagem"
          >
            <MoreHorizontal className="w-4 h-4" />
          </button>
        </div>

        {/* Bottom overlapping child avatar card + timeline */}
        <div
          className={`relative z-20 px-2.5 pb-2.5 flex flex-col gap-2 min-h-0 ${
            trackingExpanded ? 'max-h-[72%]' : 'shrink-0'
          }`}
        >
          {/* Card 1: Overlapping circular child photo + name + tracking started time */}
          <div className="relative shrink-0 bg-white text-zinc-950 rounded-2xl shadow-[0_8px_28px_rgba(0,0,0,0.22)] border border-zinc-200/90 px-3.5 pt-2.5 pb-3">
            <button
              type="button"
              onClick={() => setTrackingExpanded((v) => !v)}
              className="mx-auto mb-1.5 block w-10 h-1 rounded-full bg-zinc-300 cursor-pointer"
              aria-label="Expandir ou recolher detalhes"
            />
            <div className="flex items-center justify-between gap-3">
              <div className="flex items-center gap-3 min-w-0">
                <div className="-mt-11 w-16 h-16 rounded-full overflow-hidden border-[3px] border-white bg-zinc-100 text-[#e11d2e] shadow-md grid place-items-center text-base font-black shrink-0 ring-1 ring-zinc-200">
                  {trackedKid.photoUrl ? (
                    <img
                      src={trackedKid.photoUrl}
                      alt={trackedKid.fullName}
                      className="w-full h-full object-cover"
                    />
                  ) : (
                    getInitials(trackedKid.fullName)
                  )}
                </div>
                <div className="min-w-0">
                  <div className="text-base font-black text-zinc-950 truncate leading-tight">
                    {trackedKid.fullName}
                  </div>
                  <div className="text-[10px] font-semibold text-zinc-500 truncate">
                    {journeyLabel}
                  </div>
                </div>
              </div>

              <div className="text-right shrink-0">
                <div className="text-[10px] font-bold text-emerald-600 leading-tight">
                  {hasRecentGps ? 'Rastreio iniciado às' : 'Previsão de saída'}
                </div>
                <div className="text-xs font-black font-mono text-zinc-900 mt-0.5">
                  {startedLabel}
                </div>
              </div>
            </div>
          </div>

          {/* Card 2: 3-node timeline + address pin + optional expanded drawer */}
          <div
            onTouchMove={(e) => e.stopPropagation()}
            onWheel={(e) => e.stopPropagation()}
            className={`bg-white text-zinc-950 rounded-2xl shadow-[0_8px_28px_rgba(0,0,0,0.2)] border border-zinc-200/90 px-3.5 py-3 space-y-2.5 touch-pan-y overscroll-contain ${
              trackingExpanded ? 'flex-1 min-h-0 overflow-y-auto' : 'shrink-0'
            }`}
          >
            <div className="space-y-1.5">
              <div className="flex items-center gap-2">
                <div className="w-7 h-7 rounded-full bg-red-50 border-2 border-red-600 text-red-600 grid place-items-center text-[11px] font-black shrink-0">
                  P
                </div>
                <div className="flex-1 h-1.5 rounded-full bg-zinc-200 overflow-hidden">
                  <div
                    className="h-full rounded-full bg-amber-400 transition-all duration-500"
                    style={{ width: `${Math.min(100, stage.barPct * 2)}%` }}
                  />
                </div>
                <div className="w-7 h-7 rounded-lg bg-zinc-100 border border-zinc-300 text-zinc-700 grid place-items-center shrink-0">
                  <Bus className="w-3.5 h-3.5" />
                </div>
                <div className="flex-1 h-1.5 rounded-full bg-zinc-200 overflow-hidden">
                  <div
                    className="h-full rounded-full bg-emerald-500 transition-all duration-500"
                    style={{ width: `${Math.max(0, (stage.barPct - 50) * 2)}%` }}
                  />
                </div>
                <div className="w-7 h-7 rounded-lg bg-zinc-100 border border-zinc-300 text-zinc-700 grid place-items-center shrink-0">
                  <School className="w-3.5 h-3.5" />
                </div>
              </div>
              <div className="flex items-center justify-between text-[10px] font-bold text-zinc-800 font-mono">
                <span>{startedLabel}</span>
                <span className="font-sans text-[10px] text-zinc-500 truncate px-2">
                  {trackedKid.schoolName}
                </span>
                <span>{eta ? eta.arrivalHHMM : '07:15'}</span>
              </div>
            </div>

            <div className="flex items-center gap-1.5 text-[11px] text-zinc-600 pt-1.5 border-t border-zinc-100">
              <MapPin className="w-3.5 h-3.5 text-zinc-400 shrink-0" />
              <span className="truncate font-medium">
                {nextStopLabel} · {trackedKid.schoolName}
              </span>
            </div>

            {trackingExpanded && (
              <div className="pt-2.5 border-t border-zinc-100 space-y-2.5">
                {/* Summary header: status dot + name/route + big headline + PIN Seguro */}
                <div className="flex items-start justify-between gap-2">
                  <div className="min-w-0">
                    <div className="flex items-center gap-1.5 text-[10px] font-bold uppercase tracking-wider text-zinc-500">
                      <span
                        className={`w-1.5 h-1.5 rounded-full shrink-0 ${
                          hasRecentGps ? 'bg-emerald-500 animate-pulse' : 'bg-zinc-400'
                        }`}
                      />
                      <span className="truncate">
                        {trackedKid.fullName} · {trackedKid.routeCode}
                      </span>
                    </div>
                    <div className="text-lg font-black tracking-tight text-zinc-950 leading-tight mt-0.5">
                      {summaryHeadline}
                    </div>
                    <div className="text-[11px] text-zinc-500 font-medium truncate">
                      Paragem: <strong className="text-zinc-800">{trackedKid.stopName}</strong>
                      {!hasRecentGps && (
                        <span className="ml-1.5 text-zinc-400 tabular-nums">
                          · {lastUpdatedShort ? `Última: ${lastUpdatedShort}` : 'Sem GPS recente'}
                        </span>
                      )}
                    </div>
                  </div>

                  <button
                    type="button"
                    onClick={() => void onRotatePin(trackedKid.id)}
                    className="rounded-2xl bg-emerald-50 hover:bg-emerald-100 border border-emerald-200 px-2.5 py-1.5 text-center shrink-0 cursor-pointer transition"
                    title="Toque para revelar ou atualizar o PIN Seguro"
                  >
                    <div className="text-[8px] font-black uppercase tracking-wider text-emerald-700">
                      PIN Seguro
                    </div>
                    <div className="text-base font-mono font-black text-emerald-800 leading-tight tabular-nums">
                      {displayedPin}
                    </div>
                  </button>
                </div>

                {/* 4-stage journey strip: Partida · A caminho · A bordo · Escola */}
                <div className="grid grid-cols-4 gap-1 pt-0.5">
                  {[
                    { step: 1, label: 'Partida' },
                    { step: 2, label: 'A caminho' },
                    { step: 3, label: 'A bordo' },
                    { step: 4, label: 'Escola' },
                  ].map((item) => {
                    const active = summaryStep >= item.step;
                    const isCurrent = summaryStep === item.step;
                    return (
                      <div key={item.step} className="flex flex-col gap-1">
                        <div
                          className={`h-1.5 rounded-full transition-colors ${
                            active
                              ? summaryStep === 4
                                ? 'bg-emerald-600'
                                : isCurrent
                                  ? 'bg-[#e11d2e]'
                                  : 'bg-zinc-900'
                              : 'bg-zinc-200'
                          }`}
                        />
                        <span
                          className={`text-[9px] font-bold text-center truncate ${
                            active ? 'text-zinc-900' : 'text-zinc-400'
                          }`}
                        >
                          {item.label}
                        </span>
                      </div>
                    );
                  })}
                </div>

                {/* Driver strip with Share, Message, and Call actions */}
                <div className="rounded-2xl bg-zinc-50 border border-zinc-200/80 p-2.5 space-y-2">
                  <div className="flex items-center gap-2.5">
                    <div className="w-9 h-9 rounded-xl overflow-hidden bg-[#09090b] text-white grid place-items-center font-black text-xs shrink-0">
                      {driverPhoto ? (
                        <img
                          src={driverPhoto}
                          alt={driverName ?? 'Motorista'}
                          className="w-full h-full object-cover"
                        />
                      ) : driverName ? (
                        getInitials(driverName)
                      ) : (
                        <UserRound className="w-4 h-4" />
                      )}
                    </div>
                    <div className="flex-1 min-w-0">
                      <div className="font-extrabold text-xs text-zinc-950 truncate">
                        {driverName || 'Por atribuir'}
                      </div>
                      <div className="text-[10px] text-zinc-500 font-medium truncate tabular-nums">
                        {busSummaryLabel}
                      </div>
                    </div>
                    <div className="flex items-center gap-1.5 shrink-0">
                      <button
                        type="button"
                        onClick={() => void handleShareTrip()}
                        className="rounded-full bg-zinc-200/80 hover:bg-zinc-300 active:scale-95 text-zinc-900 w-8 h-8 grid place-items-center cursor-pointer transition"
                        title="Partilhar resumo da viagem"
                        aria-label="Partilhar viagem"
                      >
                        {shareFeedback ? (
                          <Check className="w-3.5 h-3.5 text-emerald-700" />
                        ) : (
                          <Share2 className="w-3.5 h-3.5" />
                        )}
                      </button>
                      <button
                        type="button"
                        onClick={() => setMessageOpen((v) => !v)}
                        className={`rounded-full w-8 h-8 grid place-items-center cursor-pointer active:scale-95 transition ${
                          messageOpen
                            ? 'bg-zinc-900 text-white'
                            : 'bg-zinc-200/80 hover:bg-zinc-300 text-zinc-900'
                        }`}
                        title="Enviar mensagem rápida ao motorista"
                        aria-label="Enviar mensagem ao motorista"
                      >
                        <MessageSquare className="w-3.5 h-3.5" />
                      </button>
                      {telHref ? (
                        <a
                          href={telHref}
                          className="rounded-full bg-[#e11d2e] hover:bg-[#c81827] active:scale-95 text-white w-8 h-8 grid place-items-center transition"
                          title="Ligar ao motorista"
                          aria-label="Ligar ao motorista"
                        >
                          <Phone className="w-3.5 h-3.5" />
                        </a>
                      ) : (
                        <span
                          className="rounded-full bg-zinc-200 text-zinc-400 w-8 h-8 grid place-items-center cursor-not-allowed"
                          title="Motorista sem contacto"
                        >
                          <Phone className="w-3.5 h-3.5" />
                        </span>
                      )}
                    </div>
                  </div>

                  {shareFeedback && (
                    <div className="text-[10px] font-bold text-emerald-700 text-right">
                      {shareFeedback}
                    </div>
                  )}

                  {messageOpen && (
                    <div className="flex flex-wrap gap-1.5 pt-1 border-t border-zinc-200/80">
                      {[
                        'Já estamos na paragem.',
                        'A descer agora.',
                        'Recebemos a criança, obrigado!',
                      ].map((preset) => (
                        <button
                          key={preset}
                          type="button"
                          onClick={() => handleQuickSms(preset)}
                          className="px-2.5 py-1 rounded-lg bg-white border border-zinc-200 text-[10px] font-semibold text-zinc-800 hover:bg-[#e11d2e] hover:text-white hover:border-[#e11d2e] transition cursor-pointer"
                        >
                          {preset}
                        </button>
                      ))}
                    </div>
                  )}
                </div>
              </div>
            )}
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="space-y-4">
      <input
        ref={fileInputRef}
        type="file"
        accept="image/*"
        className="hidden"
        onChange={handleFileChange}
      />

      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <h3 className="text-base font-black text-white tracking-tight">
            Os Meus Educandos
          </h3>
          <p className="text-xs text-slide-dim">
            Acompanhe o percurso, o motorista e o autocarro de cada educando em tempo real.
          </p>
        </div>
        <span className="rounded-full bg-white/10 px-3 py-1 text-[11px] font-bold text-white tabular-nums">
          {students.length} {students.length === 1 ? 'educando' : 'educandos'}
        </span>
      </div>

      {uploadError && (
        <div className="rounded-xl bg-red-500/15 border border-red-500/35 px-3.5 py-2.5 text-xs text-red-200 flex items-center justify-between gap-2">
          <span>{uploadError}</span>
          <button
            type="button"
            onClick={() => setUploadError(null)}
            className="underline font-bold cursor-pointer shrink-0"
          >
            Fechar
          </button>
        </div>
      )}

      {students.length === 0 ? (
        <div className="rounded-2xl bg-slide-surface border border-white/10 p-6 text-center space-y-2">
          <School className="w-8 h-8 text-slide-dim mx-auto" />
          <div className="text-sm font-bold text-white">Nenhum educando vinculado ainda</div>
          <p className="text-xs text-slide-dim max-w-sm mx-auto">
            Assim que a escola vincular o seu filho(a) à sua conta, ele aparecerá aqui com foto, motorista, autocarro e rastreio ao vivo.
          </p>
        </div>
      ) : (
        <div className="space-y-4">
          {students.map((kid) => {
            const isSelected = selectedStudentId === kid.id;
            const stage = getJourneyStage(kid.currentJourneyState);
            const wsLive = liveRouteProgress[kid.routeCode];
            const isLive =
              wsLive?.lat != null || kid.activeTrip?.gpsStatus === 'live';
            const startedTime = formatTimeShort(kid.activeTrip?.lastLocationAt);
            const driverName = kid.activeTrip?.driverName ?? kid.assignedDriverName ?? null;
            const driverPhone = kid.activeTrip?.driverPhone ?? kid.assignedDriverPhone ?? null;
            const driverPhoto = kid.activeTrip?.driverPhotoUrl ?? kid.assignedDriverPhotoUrl ?? null;
            const fleetNumber = kid.activeTrip?.fleetNumber ?? kid.assignedFleetNumber ?? null;
            const vehiclePlate = kid.activeTrip?.vehiclePlate ?? kid.assignedVehiclePlate ?? null;
            const telHref = driverPhone ? `tel:${driverPhone.replace(/\s+/g, '')}` : null;
            const statusText =
              kid.currentJourneyState === 'absent'
                ? 'Ausente hoje'
                : kid.currentJourneyState === 'handed_over'
                  ? 'Entregue'
                  : isLive && startedTime
                    ? `Rastreio ativo · ${startedTime}`
                    : JOURNEY_LABELS[kid.currentJourneyState] ?? kid.currentJourneyState;

            const routeCfg = kid.route ?? resolveRouteByCode(routes, kid.routeCode);
            const realLat =
              wsLive?.lat != null && Number.isFinite(wsLive.lat)
                ? wsLive.lat
                : kid.activeTrip?.lastLat != null
                  ? Number(kid.activeTrip.lastLat)
                  : NaN;
            const realLng =
              wsLive?.lng != null && Number.isFinite(wsLive.lng)
                ? wsLive.lng
                : kid.activeTrip?.lastLng != null
                  ? Number(kid.activeTrip.lastLng)
                  : NaN;
            const eta =
              isLive && Number.isFinite(realLat) && Number.isFinite(realLng) && routeCfg
                ? computeRemainingStopsEta(routeCfg.stops, routeCfg.pathCoordinates, realLat, realLng, {
                    targetStopName: kid.stopName,
                    destinationIsFinalStop:
                      kid.currentJourneyState === 'boarded' ||
                      kid.currentJourneyState === 'in_transit',
                    delayed: kid.activeTrip?.state === 'delayed',
                  })
                : null;

            return (
              <div
                key={kid.id}
                onClick={() => onSelectStudent(kid.id)}
                className={`rounded-2xl bg-slide-surface border p-4 sm:p-5 space-y-4 transition shadow-lg shadow-black/20 ${
                  isSelected
                    ? 'border-slide-accent/60 ring-1 ring-slide-accent/25'
                    : 'border-white/10 hover:border-white/20'
                }`}
              >
                {/* Top row: child photo + name + live status */}
                <div className="flex items-start justify-between gap-3">
                  <div className="flex items-center gap-3 min-w-0">
                    <div className="relative shrink-0">
                      <div className="w-14 h-14 rounded-full overflow-hidden border-2 border-white/15 bg-slide-accent/20 text-slide-accent grid place-items-center text-base font-black">
                        {kid.photoUrl ? (
                          <img
                            src={kid.photoUrl}
                            alt={kid.fullName}
                            className="w-full h-full object-cover"
                          />
                        ) : (
                          getInitials(kid.fullName)
                        )}
                      </div>
                      <button
                        type="button"
                        onClick={(e) => {
                          e.stopPropagation();
                          triggerPhotoPicker(kid.id);
                        }}
                        disabled={uploadingId === kid.id}
                        title="Atualizar foto do educando"
                        className="absolute -bottom-0.5 -right-0.5 w-6 h-6 rounded-full bg-slide-bg border border-white/25 hover:border-slide-accent text-white grid place-items-center cursor-pointer transition disabled:opacity-50"
                      >
                        <Camera className="w-3 h-3" />
                      </button>
                    </div>

                    <div className="min-w-0">
                      <div className="text-base font-black text-white truncate">{kid.fullName}</div>
                      <div className="text-[11px] text-slide-dim truncate">
                        {kid.schoolName} · <span className="font-mono text-slide-accent">{kid.routeCode}</span>
                      </div>
                    </div>
                  </div>

                  <div className="text-right shrink-0">
                    <div className={`text-[11px] font-bold ${isLive ? 'text-emerald-300' : stage.toneClass}`}>
                      {statusText}
                    </div>
                    <button
                      type="button"
                      onClick={(e) => {
                        e.stopPropagation();
                        onSelectStudent(kid.id);
                        void onRotatePin(kid.id);
                      }}
                      className="mt-1 inline-flex items-center gap-1 rounded-md bg-slide-bg border border-white/15 hover:border-slide-ok/50 px-2 py-0.5 text-[10px] font-mono font-bold text-white cursor-pointer"
                      title="Revelar ou gerar novo PIN seguro"
                    >
                      <KeyRound className="w-3 h-3 text-slide-ok" />
                      <span>
                        PIN:{' '}
                        {isSelected && revealedPin
                          ? revealedPin
                          : kid.handoverCredential?.maskedDisplay ?? '••••'}
                      </span>
                    </button>
                  </div>
                </div>

                {/* Middle: 3-node journey timeline (Partida -> Paragem -> Escola) */}
                <div className="rounded-xl bg-slide-bg/80 border border-white/10 px-3.5 py-3 space-y-2">
                  <div className="flex items-center gap-2">
                    <div
                      className={`w-7 h-7 rounded-full grid place-items-center shrink-0 border ${
                        stage.step >= 1
                          ? 'bg-red-500/20 border-red-400/50 text-red-300'
                          : 'bg-white/5 border-white/15 text-slide-dim'
                      }`}
                    >
                      <MapPin className="w-3.5 h-3.5" />
                    </div>

                    <div className="flex-1 h-1.5 rounded-full bg-white/10 overflow-hidden">
                      <div
                        className="h-full rounded-full bg-amber-400 transition-all duration-500"
                        style={{ width: `${Math.min(100, stage.barPct * 2)}%` }}
                      />
                    </div>

                    <div
                      className={`w-7 h-7 rounded-lg grid place-items-center shrink-0 border ${
                        stage.step >= 2
                          ? 'bg-emerald-500/20 border-emerald-400/50 text-emerald-300'
                          : 'bg-white/5 border-white/15 text-slide-dim'
                      }`}
                    >
                      <Bus className="w-3.5 h-3.5" />
                    </div>

                    <div className="flex-1 h-1.5 rounded-full bg-white/10 overflow-hidden">
                      <div
                        className="h-full rounded-full bg-emerald-400 transition-all duration-500"
                        style={{ width: `${Math.max(0, (stage.barPct - 50) * 2)}%` }}
                      />
                    </div>

                    <div
                      className={`w-7 h-7 rounded-lg grid place-items-center shrink-0 border ${
                        stage.step >= 3
                          ? 'bg-[#e11d2e]/15 border-[#e11d2e]/50 text-[#e11d2e]'
                          : 'bg-white/5 border-white/15 text-slide-dim'
                      }`}
                    >
                      {kid.currentJourneyState === 'handed_over' ? (
                        <CheckCircle2 className="w-3.5 h-3.5" />
                      ) : (
                        <School className="w-3.5 h-3.5" />
                      )}
                    </div>
                  </div>

                  <div className="flex items-center justify-between text-[10px] text-slide-dim font-semibold gap-2">
                    <span className="truncate">{kid.stopName}</span>
                    <span className="font-mono shrink-0 text-white/80">
                      {startedTime ? startedTime : 'Sem saída'}
                      {eta ? ` → ${eta.arrivalHHMM}` : ''}
                    </span>
                    <span className="truncate text-right">{kid.schoolName}</span>
                  </div>
                </div>

                {/* Bottom 2-column Driver + Call | Bus + Track */}
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  {/* Driver card */}
                  <div className="rounded-xl bg-slide-bg border border-white/10 p-3.5 flex flex-col justify-between gap-3">
                    <div className="flex items-center gap-2.5 min-w-0">
                      <div className="w-10 h-10 rounded-full overflow-hidden bg-white/10 text-white border border-white/20 grid place-items-center shrink-0">
                        {driverPhoto ? (
                          <img
                            src={driverPhoto}
                            alt={driverName ?? 'Motorista'}
                            className="w-full h-full object-cover"
                          />
                        ) : (
                          <UserRound className="w-5 h-5" />
                        )}
                      </div>
                      <div className="min-w-0">
                        <div className="text-[10px] text-slide-dim font-semibold">Motorista</div>
                        <div className="text-sm font-black text-white truncate">
                          {driverName || 'Por atribuir'}
                        </div>
                      </div>
                    </div>

                    {telHref ? (
                      <a
                        href={telHref}
                        onClick={(e) => e.stopPropagation()}
                        className="w-full rounded-xl bg-[#e11d2e] hover:bg-[#c81827] text-white py-2.5 text-xs font-bold inline-flex items-center justify-center gap-1.5 transition"
                      >
                        <Phone className="w-3.5 h-3.5" />
                        <span>Ligar</span>
                      </a>
                    ) : (
                      <button
                        type="button"
                        disabled
                        className="w-full rounded-xl bg-white/5 border border-white/10 text-slide-dim py-2.5 text-xs font-semibold cursor-not-allowed"
                      >
                        Sem contacto
                      </button>
                    )}
                  </div>

                  {/* Bus + Track card */}
                  <div className="rounded-xl bg-slide-bg border border-white/10 p-3.5 flex flex-col justify-between gap-3">
                    <div className="flex items-center gap-2.5 min-w-0">
                      <div className="w-10 h-10 rounded-xl bg-emerald-500/15 text-emerald-300 border border-emerald-500/30 grid place-items-center shrink-0">
                        <Bus className="w-5 h-5" />
                      </div>
                      <div className="min-w-0">
                        <div className="text-[10px] text-slide-dim font-semibold">Autocarro</div>
                        <div className="text-sm font-black text-white truncate">
                          {fleetNumber != null
                            ? `Autocarro #${fleetNumber}`
                            : kid.routeCode}
                        </div>
                        {vehiclePlate && (
                          <div className="text-[10px] font-mono text-slide-dim truncate">
                            {vehiclePlate}
                          </div>
                        )}
                      </div>
                    </div>

                    <button
                      type="button"
                      onClick={(e) => {
                        e.stopPropagation();
                        onTrackStudent(kid.id);
                      }}
                      className="w-full rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white py-2.5 text-xs font-bold inline-flex items-center justify-center gap-1.5 cursor-pointer transition"
                    >
                      <Navigation className="w-3.5 h-3.5" />
                      <span>Rastrear</span>
                    </button>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
