import { useState } from 'react';
import { Eye, EyeOff, Globe, Lock, Mail, ShieldCheck, User } from 'lucide-react';
import { useAuth } from '@/contexts/AuthContext';
import { LegalComplianceModal, type LegalTab } from '@/components/LegalComplianceModal';
import {
  API_BASE_URL,
  APP_TARGET,
  getActiveApiBaseUrl,
  isNativeCapacitor,
  setSavedApiBaseUrl,
} from '@/lib/runtime-config';

interface AuthGatePanelProps {
  title?: string;
  subtitle?: string;
  badgeText?: string;
  variant?: 'client' | 'driver' | 'portal';
}

function UrbanFacadeBackdrop({ dark }: { dark: boolean }) {
  const fillPrimary = dark ? '#27272a' : '#d4d4d8';
  const fillSecondary = dark ? '#1f1f23' : '#e4e4e7';
  const fillHighlight = dark ? '#323238' : '#ededf0';
  const strokeColor = dark ? 'rgba(255,255,255,0.06)' : 'rgba(9,9,11,0.06)';

  return (
    <div className="pointer-events-none absolute inset-0 overflow-hidden" aria-hidden="true">
      <svg
        viewBox="0 0 430 932"
        preserveAspectRatio="xMidYMid slice"
        className="h-full w-full"
      >
        {/* Background gradient wash */}
        <defs>
          <linearGradient id={dark ? 'mobusBgDark' : 'mobusBgLight'} x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor={dark ? '#1d1d20' : '#f4f4f5'} />
            <stop offset="52%" stopColor={dark ? '#131316' : '#fafafa'} />
            <stop offset="100%" stopColor={dark ? '#0d0d10' : '#efefef'} />
          </linearGradient>
        </defs>
        <rect width="430" height="932" fill={`url(#${dark ? 'mobusBgDark' : 'mobusBgLight'})`} />

        {/* Architectural vertical towers — left flank */}
        <polygon points="0,0 112,0 146,560 0,720" fill={fillSecondary} opacity={dark ? '0.68' : '0.45'} />
        <polygon points="22,0 98,0 124,520 56,560" fill={fillPrimary} opacity={dark ? '0.52' : '0.32'} />
        <polygon points="104,80 162,120 176,560 126,560" fill={fillHighlight} opacity={dark ? '0.35' : '0.36'} />

        {/* Architectural vertical towers — right flank */}
        <polygon points="430,0 318,0 284,560 430,720" fill={fillSecondary} opacity={dark ? '0.68' : '0.45'} />
        <polygon points="408,0 332,0 306,520 374,560" fill={fillPrimary} opacity={dark ? '0.52' : '0.32'} />
        <polygon points="326,80 268,120 254,560 304,560" fill={fillHighlight} opacity={dark ? '0.35' : '0.36'} />

        {/* Subtle distant center skyline */}
        <rect x="172" y="190" width="32" height="390" fill={fillSecondary} opacity={dark ? '0.35' : '0.28'} />
        <rect x="210" y="140" width="28" height="440" fill={fillPrimary} opacity={dark ? '0.3' : '0.24'} />
        <rect x="242" y="230" width="24" height="350" fill={fillSecondary} opacity={dark ? '0.28' : '0.22'} />

        {/* Perspective street grid lines */}
        <g stroke={strokeColor} strokeWidth="1">
          <line x1="215" y1="540" x2="0" y2="932" />
          <line x1="215" y1="540" x2="430" y2="932" />
          <line x1="215" y1="540" x2="108" y2="932" />
          <line x1="215" y1="540" x2="322" y2="932" />
          <line x1="0" y1="160" x2="118" y2="210" />
          <line x1="0" y1="270" x2="128" y2="310" />
          <line x1="0" y1="380" x2="136" y2="410" />
          <line x1="0" y1="490" x2="144" y2="510" />
          <line x1="430" y1="160" x2="312" y2="210" />
          <line x1="430" y1="270" x2="302" y2="310" />
          <line x1="430" y1="380" x2="294" y2="410" />
          <line x1="430" y1="490" x2="286" y2="510" />
        </g>

        {/* Subtle horizontal window bands */}
        <g stroke={strokeColor} strokeWidth="0.75">
          {[110, 150, 190, 230, 270, 310, 350, 390, 430, 470].map((y) => (
            <line key={`l-${y}`} x1="24" y1={y} x2="108" y2={y + 24} />
          ))}
          {[110, 150, 190, 230, 270, 310, 350, 390, 430, 470].map((y) => (
            <line key={`r-${y}`} x1="406" y1={y} x2="322" y2={y + 24} />
          ))}
        </g>
      </svg>

      {/* Clean veil scrim so brand & inputs maintain high legibility */}
      <div
        className={
          dark
            ? 'absolute inset-0 bg-gradient-to-b from-black/45 via-black/35 to-black/75'
            : 'absolute inset-0 bg-gradient-to-b from-white/70 via-white/82 to-white/94'
        }
      />
    </div>
  );
}

export function AuthGatePanel({
  title = 'MôBus',
  subtitle = '',
  badgeText = 'Acesso Protegido · Firebase Auth + Firestore',
  variant = 'portal',
}: AuthGatePanelProps) {
  const { signInWithEmail, authError } = useAuth();
  const [busy, setBusy] = useState(false);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [showForgotHelp, setShowForgotHelp] = useState(false);
  const [legalTab, setLegalTab] = useState<LegalTab | null>(null);
  const [serverUrlInput, setServerUrlInput] = useState(() => getActiveApiBaseUrl());
  const [serverSavedMsg, setServerSavedMsg] = useState<string | null>(null);
  const showNativeServerConfig = isNativeCapacitor() && !API_BASE_URL;
  const [serverDrawerOpen, setServerDrawerOpen] = useState(
    () => showNativeServerConfig && !getActiveApiBaseUrl()
  );

  async function handleEmailSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (!email.trim() || !password) return;
    if (showNativeServerConfig && serverUrlInput.trim()) {
      setSavedApiBaseUrl(serverUrlInput);
    }
    setBusy(true);
    try {
      await signInWithEmail({ email, password });
    } catch {
      // authError displays feedback
    } finally {
      setBusy(false);
    }
  }

  function handleSaveServerUrl() {
    const saved = setSavedApiBaseUrl(serverUrlInput);
    if (!saved) {
      setServerSavedMsg('Indique um URL válido (https://...run.app).');
      return;
    }
    setServerUrlInput(saved);
    setServerSavedMsg(`Servidor guardado: ${saved}`);
    setServerDrawerOpen(false);
  }

  // Minimal full-bleed mobile login screen matching the rider (white) & driver (black) mockups
  if (variant === 'client' || variant === 'driver') {
    const isDark = variant === 'driver';
    const minHeightClass = APP_TARGET !== 'hub' ? 'min-h-[100dvh]' : 'min-h-[calc(100dvh-3.5rem)]';

    return (
      <div
        className={`relative ${minHeightClass} w-full flex flex-col justify-between overflow-x-hidden px-6 pt-[max(clamp(1rem,3.5dvh,2.5rem),env(safe-area-inset-top))] pb-[max(clamp(1rem,3dvh,2rem),env(safe-area-inset-bottom))] ${
          isDark ? 'bg-[#141417] text-white' : 'bg-[#f6f6f7] text-[#09090b]'
        }`}
      >
        <UrbanFacadeBackdrop dark={isDark} />

        {/* Discreet top bar strictly for native APK server URL setup when not baked in */}
        <div className="relative z-10 flex items-center justify-end min-h-[clamp(24px,4dvh,40px)]">
          {showNativeServerConfig && (
            <button
              type="button"
              onClick={() => setServerDrawerOpen((v) => !v)}
              className={`inline-flex items-center gap-1.5 min-h-[40px] px-3 text-xs font-medium transition-colors cursor-pointer whitespace-nowrap shrink-0 focus-visible:outline-none focus-visible:ring-2 ${
                isDark
                  ? 'text-white/75 hover:text-white focus-visible:ring-[#ff0000]/70'
                  : 'text-neutral-600 hover:text-neutral-950 focus-visible:ring-[#e00000]/50'
              }`}
            >
              <Globe className="w-3.5 h-3.5" />
              <span>Servidor</span>
            </button>
          )}
        </div>

        {/* Center Brand & Login Form — spacing scales fluidly with phone height */}
        <div className="relative z-10 mx-auto w-full max-w-[348px] flex flex-col items-center my-auto py-[clamp(0.75rem,3dvh,2rem)]">
          <div className="flex flex-col items-center mb-[clamp(1.75rem,7.5dvh,4.75rem)]">
            <img
              src={isDark ? '/mobus-logo-dark.png' : '/mobus-logo-light.png'}
              alt="MôBus"
              width={1019}
              height={646}
              draggable={false}
              className="w-[clamp(185px,min(62vw,28dvh),265px)] h-auto select-none object-contain"
            />
          </div>

          {showNativeServerConfig && serverDrawerOpen && (
            <div
              className={`w-full mb-[clamp(0.75rem,2dvh,1.25rem)] p-3.5 border text-xs space-y-2 ${
                isDark
                  ? 'bg-zinc-900/90 border-white/15 text-white'
                  : 'bg-white/95 border-neutral-200 text-neutral-900 shadow-sm'
              }`}
            >
              <label htmlFor="mobus-server-url" className="block font-medium">
                URL do servidor (Cloud Run)
              </label>
              <div className="flex gap-2">
                <input
                  id="mobus-server-url"
                  type="url"
                  autoCapitalize="none"
                  autoCorrect="off"
                  value={serverUrlInput}
                  onChange={(e) => {
                    setServerUrlInput(e.target.value);
                    setServerSavedMsg(null);
                  }}
                  placeholder="https://seu-servico.run.app"
                  className={`flex-1 min-w-0 px-3 py-2 text-xs border outline-none ${
                    isDark
                      ? 'bg-black/60 border-white/15 text-white placeholder:text-zinc-500 focus:border-[#ff0000]'
                      : 'bg-neutral-50 border-neutral-300 text-neutral-900 placeholder:text-neutral-400 focus:border-[#e00000]'
                  }`}
                />
                <button
                  type="button"
                  onClick={handleSaveServerUrl}
                  className="px-3 py-2 text-xs font-semibold bg-[#e00000] hover:bg-[#b80000] text-white shrink-0 cursor-pointer transition-colors"
                >
                  Guardar
                </button>
              </div>
              {serverSavedMsg && (
                <p className={`text-[11px] ${isDark ? 'text-emerald-300' : 'text-emerald-700'}`}>
                  {serverSavedMsg}
                </p>
              )}
            </div>
          )}

          {authError && (
            <div
              role="alert"
              className={`w-full mb-[clamp(0.75rem,2dvh,1.1rem)] px-3.5 py-2.5 text-xs border ${
                isDark
                  ? 'bg-red-950/75 border-red-500/50 text-red-100'
                  : 'bg-red-50 border-red-200 text-red-800'
              }`}
            >
              {authError}
            </div>
          )}

          <form onSubmit={handleEmailSubmit} className="w-full space-y-[clamp(0.7rem,1.8dvh,1.1rem)]">
            {/* Joined stacked white inputs matching mockup */}
            <div
              className={`w-full bg-white text-neutral-900 overflow-hidden ${
                isDark ? 'shadow-md' : 'border border-neutral-200/90 shadow-[0_2px_10px_rgba(0,0,0,0.04)]'
              }`}
            >
              <div className="flex items-center px-3.5 min-h-[clamp(46px,6.2dvh,54px)]">
                <User className="w-4 h-4 text-neutral-400 shrink-0 mr-3" aria-hidden="true" />
                <input
                  required
                  type="text"
                  autoCapitalize="none"
                  autoCorrect="off"
                  autoComplete="username"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  placeholder="Utilizador ou e-mail"
                  aria-label="Utilizador ou e-mail"
                  className="w-full bg-transparent text-[14px] text-neutral-900 placeholder:text-neutral-400 outline-none py-2.5"
                />
              </div>
              <div className="h-px w-full bg-neutral-200" />
              <div className="flex items-center px-3.5 min-h-[clamp(46px,6.2dvh,54px)]">
                <Lock className="w-4 h-4 text-neutral-400 shrink-0 mr-3" aria-hidden="true" />
                <input
                  required
                  type={showPassword ? 'text' : 'password'}
                  autoComplete="current-password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  placeholder="Palavra-passe"
                  aria-label="Palavra-passe"
                  className="w-full bg-transparent text-[14px] text-neutral-900 placeholder:text-neutral-400 outline-none py-2.5"
                />
                <button
                  type="button"
                  onClick={() => setShowPassword((v) => !v)}
                  aria-label={showPassword ? 'Ocultar palavra-passe' : 'Mostrar palavra-passe'}
                  className="min-h-[40px] min-w-[36px] flex items-center justify-center text-neutral-400 hover:text-[#e00000] cursor-pointer transition-colors -mr-1.5"
                >
                  {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                </button>
              </div>
            </div>

            <button
              type="submit"
              disabled={busy}
              className={`w-full min-h-[clamp(46px,6.2dvh,54px)] text-[12px] font-bold tracking-[0.14em] uppercase text-white transition-colors cursor-pointer disabled:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-offset-2 ${
                isDark
                  ? 'bg-[#e00000] hover:bg-[#f50000] focus-visible:ring-[#ff3333] focus-visible:ring-offset-zinc-900'
                  : 'bg-[#e00000] hover:bg-[#b80000] focus-visible:ring-[#e00000] focus-visible:ring-offset-white'
              }`}
            >
              {busy ? 'A ENTRAR...' : 'ENTRAR'}
            </button>
          </form>

          <button
            type="button"
            onClick={() => setShowForgotHelp((v) => !v)}
            className={`mt-[clamp(0.75rem,2dvh,1.25rem)] min-h-[36px] px-2 text-[12px] font-medium transition-colors cursor-pointer hover:underline focus-visible:outline-none focus-visible:underline ${
              isDark ? 'text-white/75 hover:text-white' : 'text-neutral-600 hover:text-[#e00000]'
            }`}
          >
            Esqueceu a palavra-passe?
          </button>

          {showForgotHelp && (
            <p
              className={`mt-1.5 max-w-[300px] text-center text-[11px] leading-relaxed ${
                isDark ? 'text-white/70' : 'text-neutral-600'
              }`}
            >
              Solicite a reposição da palavra-passe junto da Administração MôBus ou da sua escola.
            </p>
          )}
        </div>

        {/* Quiet legal links at bottom */}
        <div className="relative z-10 flex flex-col items-center mt-[clamp(0.75rem,2.5dvh,2rem)]">
          <div
            className={`flex items-center justify-center gap-2 text-[11px] ${
              isDark ? 'text-white/45' : 'text-neutral-500'
            }`}
          >
            <button
              type="button"
              onClick={() => setLegalTab('privacy')}
              className="hover:underline cursor-pointer whitespace-nowrap"
            >
              Privacidade
            </button>
            <span aria-hidden="true">·</span>
            <button
              type="button"
              onClick={() => setLegalTab('terms')}
              className="hover:underline cursor-pointer whitespace-nowrap"
            >
              Termos
            </button>
          </div>
        </div>

        <LegalComplianceModal
          open={legalTab !== null}
          initialTab={legalTab ?? 'privacy'}
          onClose={() => setLegalTab(null)}
        />
      </div>
    );
  }

  // Portal variant (Admin & School Portal)
  return (
    <div className="min-h-[calc(100vh-4rem)] bg-slide-bg text-slide-ink flex items-center justify-center p-5 pt-[max(1.25rem,env(safe-area-inset-top))] pb-[max(1.25rem,env(safe-area-inset-bottom))]">
      <div className="w-full max-w-md rounded-3xl bg-slide-paper-ink border border-white/10 p-6 sm:p-8 shadow-2xl space-y-5">
        <div className="flex items-center gap-3">
          <img
            src="/mobus-logo-1024.png"
            alt="MôBus"
            className="w-12 h-12 rounded-2xl object-contain p-1 border border-white/15 bg-black shrink-0"
          />
          <div>
            <div className="text-[11px] font-bold uppercase tracking-wider text-slide-accent">
              {badgeText}
            </div>
            <h1 className="text-xl font-black text-slide-paper leading-tight" style={{ fontFamily: 'var(--font-display)' }}>
              {title}
            </h1>
          </div>
        </div>

        {subtitle && <p className="text-xs text-slide-dim leading-relaxed">{subtitle}</p>}

        <div className="rounded-2xl bg-slide-bg border border-white/10 p-3.5 space-y-1.5 text-xs text-slide-dim">
          <div className="flex items-center gap-2 text-slide-paper font-bold">
            <ShieldCheck className="w-4 h-4 text-slide-ok shrink-0" />
            <span>Acesso Exclusivo a Contas Autorizadas</span>
          </div>
          <p className="text-[11px] leading-relaxed">
            As contas de Encarregado, Motorista e Escola são criadas exclusivamente pela Administração MôBus. Não é possível criar conta diretamente na app.
          </p>
        </div>

        {authError && (
          <div className="rounded-xl bg-slide-accent/15 border border-slide-accent/40 p-3 text-xs text-red-200">
            {authError}
          </div>
        )}

        {showNativeServerConfig && (
          <div className="rounded-2xl bg-slide-bg border border-white/10 p-3 space-y-2 text-xs">
            <div className="flex items-center gap-2 font-bold text-slide-paper">
              <Globe className="w-3.5 h-3.5 text-slide-accent shrink-0" />
              <span>Servidor MôBus (URL Cloud Run)</span>
            </div>
            <div className="flex gap-2">
              <input
                type="url"
                autoCapitalize="none"
                autoCorrect="off"
                value={serverUrlInput}
                onChange={(e) => {
                  setServerUrlInput(e.target.value);
                  setServerSavedMsg(null);
                }}
                placeholder="https://seu-servico.run.app"
                className="flex-1 min-w-0 rounded-xl bg-slide-paper-ink border border-white/10 px-3 py-2 text-white outline-none focus:border-slide-accent"
              />
              <button
                type="button"
                onClick={handleSaveServerUrl}
                className="rounded-xl bg-white/10 hover:bg-white/20 px-3 py-2 font-bold text-white shrink-0 cursor-pointer"
              >
                Guardar
              </button>
            </div>
            {serverSavedMsg && (
              <p className="text-[11px] text-slide-ok">{serverSavedMsg}</p>
            )}
          </div>
        )}

        <form onSubmit={handleEmailSubmit} className="space-y-2.5 text-xs">
          <input
            required
            type="text"
            autoCapitalize="none"
            autoCorrect="off"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            placeholder="Utilizador ou e-mail (ex: admin)"
            className="w-full rounded-xl bg-slide-bg border border-white/10 px-3.5 py-2.5 text-white outline-none focus:border-slide-accent"
          />
          <input
            required
            type="password"
            minLength={6}
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder="Palavra-passe"
            className="w-full rounded-xl bg-slide-bg border border-white/10 px-3.5 py-2.5 text-white outline-none focus:border-slide-accent"
          />
          <button
            type="submit"
            disabled={busy}
            className="w-full rounded-2xl bg-slide-ok text-white py-3 px-4 font-black shadow hover:opacity-95 disabled:opacity-50 transition cursor-pointer inline-flex items-center justify-center gap-2"
          >
            <Mail className="w-4 h-4" />
            <span>{busy ? 'A autenticar...' : 'Entrar com Credenciais'}</span>
          </button>
        </form>

        <div className="pt-2 border-t border-white/10 flex flex-wrap items-center justify-center gap-x-3 gap-y-1 text-[11px] text-slide-dim">
          <button
            type="button"
            onClick={() => setLegalTab('privacy')}
            className="hover:text-white underline cursor-pointer"
          >
            Política de Privacidade
          </button>
          <span>·</span>
          <button
            type="button"
            onClick={() => setLegalTab('terms')}
            className="hover:text-white underline cursor-pointer"
          >
            Termos de Serviço
          </button>
          <span>·</span>
          <button
            type="button"
            onClick={() => setLegalTab('deletion')}
            className="hover:text-white underline cursor-pointer"
          >
            Eliminação de Conta
          </button>
        </div>
      </div>

      <LegalComplianceModal
        open={legalTab !== null}
        initialTab={legalTab ?? 'privacy'}
        onClose={() => setLegalTab(null)}
      />
    </div>
  );
}
