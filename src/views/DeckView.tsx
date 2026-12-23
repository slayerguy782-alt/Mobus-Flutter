import { useCallback, useEffect, useRef, useState, type ReactNode } from "react";
import {
  Bus,
  CheckCircle2,
  Download,
  Lock,
  Monitor,
  Phone as PhoneIcon,
  ShieldCheck,
  Smartphone,
} from "lucide-react";
import { downloadDeckPptx } from "@/lib/deck-pptx";

interface DeckViewProps {
  onNavigate: (view: "mockup" | "admin" | "deck") => void;
  initialSlide?: number;
}

/* ---------- building blocks ---------- */
function Frame({ children, n }: { children: ReactNode; n: number }) {
  return (
    <div className="slide-content bg-slide-bg text-slide-ink select-none">
      {children}
      <div className="absolute bottom-10 left-24 right-24 flex justify-between slide-chrome text-slide-dim">
        <span className="font-semibold text-slide-accent">MôBus Angola</span>
        <span>
          {n} / {SLIDES.length}
        </span>
      </div>
    </div>
  );
}

function Phone({ children, className = "" }: { children: ReactNode; className?: string }) {
  return (
    <div className={`w-[400px] h-[820px] rounded-[56px] bg-slide-paper-ink p-4 shadow-2xl ${className}`}>
      <div className="h-full w-full rounded-[44px] bg-slide-paper text-slide-paper-ink overflow-hidden relative">
        <div className="absolute top-3 left-1/2 -translate-x-1/2 w-28 h-7 rounded-full bg-slide-paper-ink" />
        <div className="pt-14 px-6 h-full">{children}</div>
      </div>
    </div>
  );
}

function MapBox({ className = "" }: { className?: string }) {
  return (
    <div className={`relative rounded-3xl overflow-hidden bg-slide-line ${className}`}>
      <svg viewBox="0 0 300 300" className="absolute inset-0 w-full h-full" preserveAspectRatio="none">
        <path d="M0 80 H300 M0 200 H300 M90 0 V300 M210 0 V300" stroke="var(--slide-paper)" strokeWidth="14" />
        <path
          d="M40 260 C 90 200, 120 210, 150 150 S 230 70, 260 40"
          fill="none"
          stroke="var(--slide-accent)"
          strokeWidth="8"
          strokeDasharray="2 14"
          strokeLinecap="round"
        />
      </svg>
      <div className="absolute left-[46%] top-[44%] w-12 h-12 rounded-full bg-slide-accent text-white border-4 border-slide-paper grid place-items-center">
        <Bus className="w-6 h-6" />
      </div>
      <div className="absolute right-[10%] top-[8%] w-8 h-8 rounded-full bg-slide-paper-ink border-4 border-slide-paper" />
    </div>
  );
}

function Pill({ children, tone = "accent" }: { children: ReactNode; tone?: "accent" | "ok" }) {
  return (
    <span
      className={`slide-chrome inline-block rounded-full px-5 py-2 font-bold ${
        tone === "ok" ? "bg-slide-ok text-slide-accent-ink" : "bg-slide-accent text-slide-accent-ink"
      }`}
    >
      {children}
    </span>
  );
}

/* ---------- slides ---------- */
const ROLE_CAPABILITIES = [
  {
    role: "Encarregado",
    count: 5,
    color: "bg-slide-accent",
    items: "Mapa ao vivo · Alertas em tempo real · PIN pessoal · Recibos PDF · SOS",
  },
  {
    role: "Motorista",
    count: 6,
    color: "bg-slide-ok",
    items: "Início de viagem · GPS + fila offline · Embarque · Validação PIN · Ocorrências · Varredura final",
  },
  {
    role: "Escola",
    count: 7,
    color: "bg-amber-500",
    items: "Alunos & pais · Motoristas próprios · Viaturas próprias · Rotas · Mapa · Pedidos · CSV",
  },
  {
    role: "Equipa MôBus",
    count: 8,
    color: "bg-white",
    items: "Operação global · Contratos & faturação · Frota · SOS · Auditoria · Tarifário · Relatórios",
  },
];

const REVENUE_SCENARIOS = [
  { label: "100 alunos\n2 motoristas", studentsK: 300, schoolK: 66, totalLabel: "366 000 Kz" },
  { label: "300 alunos\n5 motoristas", studentsK: 900, schoolK: 165, totalLabel: "1 065 000 Kz" },
  { label: "500 alunos\n8 motoristas", studentsK: 1500, schoolK: 264, totalLabel: "1 764 000 Kz" },
];

const SLIDES: { title: string; render: (n: number) => ReactNode }[] = [
  {
    title: "MôBus",
    render: (n) => (
      <Frame n={n}>
        <div className="absolute inset-0 grid grid-cols-2 items-center px-24 gap-16">
          <div>
            <div className="slide-kicker text-slide-accent mb-8">Plataforma escolar · Luanda 2026</div>
            <h1 className="slide-title-lg">
              Cada viagem,
              <br />
              visível.
              <br />
              <span className="text-slide-accent">Cada criança, segura.</span>
            </h1>
            <p className="slide-subtitle text-slide-dim mt-10 max-w-[820px]">
              A MôBus equipa colégios com frota própria, motoristas e encarregados de educação com rastreio ao vivo e entrega validada por PIN.
            </p>
          </div>
          <div className="flex items-center justify-center p-8 bg-black rounded-[40px] border border-slide-surface shadow-2xl">
            <img
              src="/mobus-logo-1024.png"
              alt="MôBus"
              className="w-full max-h-[650px] object-contain drop-shadow-2xl rounded-3xl"
            />
          </div>
        </div>
      </Frame>
    ),
  },
  {
    title: "O problema",
    render: (n) => (
      <Frame n={n}>
        <div className="px-24 pt-28">
          <div className="slide-kicker text-slide-accent mb-6">O problema</div>
          <h2 className="slide-title max-w-[1550px]">As escolas já têm autocarros — falta controlo digital e visibilidade.</h2>
          <div className="grid grid-cols-3 gap-10 mt-20">
            {[
              [
                "Encarregados",
                "Esperam na paragem sem saber onde está o autocarro, a que horas chega ou se o educando já entrou.",
              ],
              [
                "Escolas (Frota Própria)",
                "Gerem motoristas próprios, rotas, presenças e avisos aos pais em papel, chamadas e mensagens soltas.",
              ],
              [
                "Gestão & Receita",
                "Falta controlo auditável de embarque, validade de documentos DNVT e cobrança mensal previsível.",
              ],
            ].map(([h, b]) => (
              <div key={h} className="rounded-3xl bg-slide-surface p-12 min-h-[340px]">
                <div className="slide-subtitle font-bold text-slide-accent mb-6">{h}</div>
                <p className="slide-body text-slide-dim">{b}</p>
              </div>
            ))}
          </div>
        </div>
      </Frame>
    ),
  },
  {
    title: "Como funciona",
    render: (n) => (
      <Frame n={n}>
        <div className="px-24 pt-28">
          <div className="slide-kicker text-slide-accent mb-6">Como funciona</div>
          <h2 className="slide-title">A escola opera a sua frota. A MôBus garante a tecnologia.</h2>
          <div className="flex items-stretch gap-6 mt-20">
            {[
              ["1", "A escola adere", "Ativa a conta escolar e regista os seus próprios motoristas, autocarros, rotas e alunos."],
              ["2", "O motorista conduz", "Inicia a viagem na App Motorista, partilha GPS ao vivo e regista o embarque."],
              ["3", "A escola acompanha", "Gere presenças, alertas de atraso e documentação DNVT em tempo real no portal."],
              ["4", "Os pais veem ao vivo", "Acompanham o mapa, recebem notificações instantâneas e validam a entrega com PIN."],
            ].map(([k, h, b], i) => (
              <div key={k} className="flex-1 flex items-center gap-6">
                <div className="flex-1 rounded-3xl bg-slide-surface p-10 min-h-[410px] flex flex-col">
                  <div className="w-16 h-16 rounded-full bg-slide-accent text-slide-accent-ink grid place-items-center slide-body font-bold mb-8 shrink-0">
                    {k}
                  </div>
                  <div className="slide-body font-bold mb-4 leading-tight">{h}</div>
                  <p className="slide-caption text-slide-dim leading-relaxed">{b}</p>
                </div>
                {i < 3 && <div className="slide-subtitle text-slide-accent shrink-0">→</div>}
              </div>
            ))}
          </div>
        </div>
      </Frame>
    ),
  },
  {
    title: "App do encarregado",
    render: (n) => (
      <Frame n={n}>
        <div className="absolute inset-0 grid grid-cols-[1fr_auto] items-center px-24 gap-20">
          <div>
            <div className="slide-kicker text-slide-accent mb-6">App do encarregado</div>
            <h2 className="slide-title">Saiba exatamente onde está o autocarro.</h2>
            <ul className="slide-body text-slide-dim mt-12 space-y-6 max-w-[900px]">
              <li>• Localização do autocarro ao vivo no mapa de Luanda</li>
              <li>• Identificação do motorista e matrícula atribuída pela escola</li>
              <li>• Alertas automáticos de embarque, aproximação e entrega</li>
              <li>• PIN pessoal de entrega segura e botão SOS direto</li>
            </ul>
          </div>
          <Phone>
            <div className="text-[15px] font-bold opacity-60">Bom dia, Sra. Luísa</div>
            <div className="text-[26px] font-bold mb-4" style={{ fontFamily: "var(--font-display)" }}>
              Autocarro da Maria
            </div>
            <MapBox className="h-[300px]" />
            <div className="mt-4 rounded-2xl bg-slide-accent text-slide-accent-ink p-4 flex justify-between items-center">
              <div>
                <div className="text-[13px] font-bold opacity-70">CHEGA EM</div>
                <div className="text-[30px] font-extrabold">6 min</div>
              </div>
              <div className="text-[14px] font-bold text-right">Paragem: Mutamba</div>
            </div>
            <div className="mt-4 rounded-2xl border border-slide-line p-4 flex items-center gap-3">
              <div className="w-12 h-12 rounded-full bg-slide-paper-ink text-slide-paper grid place-items-center font-bold">
                JM
              </div>
              <div className="flex-1">
                <div className="font-bold text-[16px]">João Mateus</div>
                <div className="text-[13px] opacity-60">Motorista · Autocarro 12 · LD-24-61-AB</div>
              </div>
              <PhoneIcon className="w-5 h-5 text-slide-paper-ink shrink-0" />
            </div>
            <div className="mt-3 text-[13px] rounded-xl bg-slide-line/60 p-3 flex items-center gap-2">
              <CheckCircle2 className="w-4 h-4 text-slide-ok shrink-0" />
              <span>A Maria entrou às 07:42</span>
            </div>
          </Phone>
        </div>
      </Frame>
    ),
  },
  {
    title: "App do motorista",
    render: (n) => (
      <Frame n={n}>
        <div className="absolute inset-0 grid grid-cols-[auto_1fr] items-center px-24 gap-20">
          <Phone>
            <div className="text-[26px] font-bold" style={{ fontFamily: "var(--font-display)" }}>
              Rota A · Manhã
            </div>
            <div className="text-[14px] opacity-60 mb-4">Escola Primária do Morro Bento · 18 alunos</div>
            <div className="rounded-2xl bg-slide-ok text-slide-accent-ink p-4 font-bold text-[18px] mb-4 text-center">
              ● Viagem em curso
            </div>
            {[
              ["Maria D.", true],
              ["Edson M.", true],
              ["Ana K.", false],
              ["Bruno N.", false],
              ["Sofia P.", false],
            ].map(([name, on]) => (
              <div
                key={name as string}
                className="flex justify-between items-center py-3 border-b border-slide-line text-[17px]"
              >
                <span className="font-semibold">{name}</span>
                <span className={`rounded-full px-3 py-1 text-[13px] font-bold ${on ? "bg-slide-ok text-white" : "bg-slide-line"}`}>
                  {on ? "A bordo" : "Registar"}
                </span>
              </div>
            ))}
            <div className="absolute bottom-8 left-6 right-6 rounded-2xl bg-slide-paper-ink text-slide-paper text-center py-4 font-bold text-[18px]">
              Próxima paragem · 2 min
            </div>
          </Phone>
          <div>
            <div className="slide-kicker text-slide-accent mb-6">App do motorista</div>
            <h2 className="slide-title">Tão simples que se usa num semáforo.</h2>
            <ul className="slide-body text-slide-dim mt-12 space-y-6 max-w-[900px]">
              <li>• Iniciar viagem com partilha automática de GPS e fila offline</li>
              <li>• Um toque no embarque e validação por PIN na entrega</li>
              <li>• Reportar trânsito ou incidentes à escola e aos encarregados</li>
              <li>• Varredura final obrigatória de autocarro vazio</li>
            </ul>
          </div>
        </div>
      </Frame>
    ),
  },
  {
    title: "Painel da escola e administração",
    render: (n) => (
      <Frame n={n}>
        <div className="px-24 pt-24">
          <div className="slide-kicker text-slide-accent mb-4">Painel da escola e central MôBus</div>
          <h2 className="slide-title mb-12">Motoristas, viaturas, rotas e relatórios num só lugar.</h2>
          <div className="rounded-[32px] bg-slide-paper text-slide-paper-ink p-10 grid grid-cols-[300px_1fr_520px] gap-8 h-[640px]">
            <div className="space-y-3 text-[22px] font-semibold">
              {["Resumo", "Alunos", "Motoristas", "Veículos", "Rotas & Horários", "Relatórios"].map((x, i) => (
                <div key={x} className={`rounded-xl px-5 py-3 ${i === 2 ? "bg-slide-accent text-slide-accent-ink" : ""}`}>
                  {x}
                </div>
              ))}
            </div>
            <div>
              <div className="text-[28px] font-bold mb-5">Escolas & Frota Ativa</div>
              {[
                ["Escola Primária do Morro Bento", "Ativo", "4 motoristas"],
                ["Colégio São Paulo (Maianga)", "Ativo", "2 motoristas"],
                ["Colégio São Francisco de Assis", "Pedido", "3 motoristas"],
                ["Complexo Escolar do Kilamba", "Em análise", "3 motoristas"],
              ].map(([s, st, b]) => (
                <div key={s} className="flex items-center justify-between border-b border-slide-line py-4 text-[20px]">
                  <span className="font-semibold">{s}</span>
                  <span className="opacity-60">{b}</span>
                  <Pill tone={st === "Ativo" ? "ok" : "accent"}>{st}</Pill>
                </div>
              ))}
            </div>
            <div className="flex flex-col">
              <div className="text-[28px] font-bold mb-5">Frota ao vivo</div>
              <MapBox className="flex-1" />
            </div>
          </div>
        </div>
      </Frame>
    ),
  },
  {
    title: "Viagem segura",
    render: (n) => (
      <Frame n={n}>
        <div className="px-24 pt-24">
          <div className="slide-kicker text-slide-accent mb-4">Segurança em cada etapa</div>
          <h2 className="slide-title max-w-[1550px]">Fluxo auditado do início ao fim da viagem.</h2>
          <div className="flex items-stretch gap-4 mt-16">
            {[
              ["1", "Agendada", "Motorista, viatura e lista de alunos atribuídos pela escola."],
              ["2", "Embarque", "Confirmação individual de subida com hora registada."],
              ["3", "Na Escola", "Chegada validada por GPS e atualização na secretaria."],
              ["4", "Entrega PIN", "Código de 4 dígitos validado no servidor antes da saída."],
              ["5", "Concluída", "Varredura de autocarro vazio e histórico fechado."],
            ].map(([step, name, desc], i) => (
              <div key={step} className="flex-1 flex items-center gap-4">
                <div
                  className={`flex-1 rounded-3xl p-8 min-h-[340px] border ${
                    i === 3 ? "bg-slide-accent/15 border-slide-accent" : "bg-slide-surface border-white/10"
                  }`}
                >
                  <div
                    className={`w-12 h-12 rounded-full grid place-items-center text-[22px] font-black mb-6 ${
                      i === 4 ? "bg-slide-ok text-white" : "bg-slide-accent text-white"
                    }`}
                  >
                    {step}
                  </div>
                  <div className="text-[30px] font-bold mb-3">{name}</div>
                  <p className="slide-caption text-slide-dim leading-relaxed">{desc}</p>
                </div>
                {i < 4 && <div className="text-[32px] font-bold text-slide-accent shrink-0">→</div>}
              </div>
            ))}
          </div>
          <div className="grid grid-cols-3 gap-6 mt-12">
            {[
              "PIN de entrega com bloqueio contra tentativas falhadas no servidor",
              "Notificações instantâneas aos encarregados em embarque e entrega",
              "Registo de auditoria imutável de acessos, viagens e ocorrências",
            ].map((item) => (
              <div key={item} className="rounded-2xl bg-slide-surface/80 border border-white/10 px-6 py-5 flex items-center gap-4">
                <ShieldCheck className="w-7 h-7 text-slide-ok shrink-0" />
                <span className="text-[22px] text-slide-ink font-medium leading-snug">{item}</span>
              </div>
            ))}
          </div>
        </div>
      </Frame>
    ),
  },
  {
    title: "Quem faz o quê",
    render: (n) => (
      <Frame n={n}>
        <div className="px-24 pt-24">
          <div className="slide-kicker text-slide-accent mb-4">Permissões e perfis (RBAC)</div>
          <h2 className="slide-title mb-12">Cada utilizador vê apenas o que precisa.</h2>
          <div className="grid grid-cols-[1.1fr_0.9fr] gap-12 items-stretch">
            <div className="space-y-5">
              {ROLE_CAPABILITIES.map((row) => (
                <div key={row.role} className="rounded-2xl bg-slide-surface border border-white/10 px-8 py-6">
                  <div className="flex items-center justify-between mb-2">
                    <span className="text-[28px] font-bold text-slide-ink">{row.role}</span>
                    <span className="text-[22px] font-black text-slide-accent">{row.count} módulos</span>
                  </div>
                  <p className="text-[21px] text-slide-dim leading-snug">{row.items}</p>
                </div>
              ))}
            </div>
            <div className="rounded-3xl bg-slide-surface border border-white/10 p-10 flex flex-col justify-between">
              <div>
                <div className="text-[28px] font-bold text-slide-ink mb-2">Funcionalidades ativas por perfil</div>
                <div className="text-[20px] text-slide-dim mb-10">Dados reais da arquitetura de acesso do sistema</div>
              </div>
              <div className="space-y-8 flex-1 flex flex-col justify-center">
                {ROLE_CAPABILITIES.map((row) => (
                  <div key={row.role} className="space-y-2">
                    <div className="flex justify-between text-[22px] font-bold">
                      <span>{row.role}</span>
                      <span className="text-slide-accent">{row.count}</span>
                    </div>
                    <div className="h-9 rounded-full bg-black/50 overflow-hidden p-1">
                      <div
                        className={`h-full rounded-full ${row.color}`}
                        style={{ width: `${(row.count / 8) * 100}%` }}
                      />
                    </div>
                  </div>
                ))}
              </div>
              <div className="pt-6 border-t border-white/10 flex items-center gap-3 text-[20px] text-slide-dim">
                <Lock className="w-5 h-5 text-slide-ok shrink-0" />
                <span>Isolamento rigoroso por escola e por educando vinculado</span>
              </div>
            </div>
          </div>
        </div>
      </Frame>
    ),
  },
  {
    title: "Modelo de negócio e receita",
    render: (n) => (
      <Frame n={n}>
        <div className="px-24 pt-24">
          <div className="slide-kicker text-slide-accent mb-4">Modelo de negócio · Escolas & Investidores</div>
          <h2 className="slide-title mb-12">Receita recorrente dupla: Escola + Encarregados.</h2>
          <div className="grid grid-cols-[0.95fr_1.05fr] gap-12 items-stretch">
            <div className="space-y-6 flex flex-col justify-between">
              <div className="rounded-3xl bg-slide-surface border border-slide-accent/50 p-8">
                <div className="text-[20px] font-bold uppercase tracking-wider text-slide-accent mb-2">
                  Pago pela Escola (Software)
                </div>
                <div className="text-[48px] font-black leading-none mb-3">33 000 Kz / mês</div>
                <p className="text-[22px] text-slide-dim">
                  Por motorista / autocarro na App Motorista + portal escolar de gestão completa.
                </p>
              </div>
              <div className="rounded-3xl bg-slide-surface border border-white/10 p-8">
                <div className="text-[20px] font-bold uppercase tracking-wider text-slide-ok mb-2">
                  Pago pelos Encarregados
                </div>
                <div className="text-[48px] font-black leading-none mb-3">3 000 Kz / mês</div>
                <p className="text-[22px] text-slide-dim">
                  Por educando inscrito · rastreio ao vivo, notificações em tempo real e PIN seguro.
                </p>
              </div>
              <div className="rounded-2xl bg-black/50 border border-white/10 px-7 py-5 text-[21px] text-slide-dim">
                <strong className="text-slide-ink">Opção futura (Serviço Completo):</strong> fornecimento de motoristas e frota geridos diretamente pela MôBus.
              </div>
            </div>

            <div className="rounded-3xl bg-slide-surface border border-white/10 p-10 flex flex-col justify-between">
              <div>
                <div className="text-[28px] font-bold text-slide-ink">Receita mensal estimada por escola</div>
                <div className="text-[20px] text-slide-dim mt-1">
                  Simulação ilustrativa (editável no PowerPoint) · valores em Kz
                </div>
              </div>
              <div className="grid grid-cols-3 gap-8 items-end h-[360px] pt-8 pb-4 border-b border-white/15">
                {REVENUE_SCENARIOS.map((sc) => {
                  const totalK = sc.studentsK + sc.schoolK;
                  const totalH = Math.round((totalK / 1800) * 260);
                  const schoolH = Math.max(18, Math.round((sc.schoolK / totalK) * totalH));
                  const parentH = Math.max(24, totalH - schoolH);
                  return (
                    <div key={sc.label} className="flex flex-col items-center justify-end h-full">
                      <div className="text-[22px] font-black text-slide-ink mb-3 tabular-nums">{sc.totalLabel}</div>
                      <div className="w-28 rounded-t-2xl overflow-hidden flex flex-col shadow-lg">
                        <div
                          className="bg-white text-slide-paper-ink text-[15px] font-bold grid place-items-center"
                          style={{ height: schoolH }}
                        >
                          {sc.schoolK}k
                        </div>
                        <div
                          className="bg-slide-accent text-white text-[18px] font-black grid place-items-center"
                          style={{ height: parentH }}
                        >
                          {sc.studentsK}k
                        </div>
                      </div>
                    </div>
                  );
                })}
              </div>
              <div className="grid grid-cols-3 gap-8 text-center pt-4">
                {REVENUE_SCENARIOS.map((sc) => (
                  <div key={sc.label} className="text-[20px] font-semibold text-slide-dim whitespace-pre-line">
                    {sc.label}
                  </div>
                ))}
              </div>
              <div className="flex items-center gap-8 pt-4 text-[19px]">
                <div className="flex items-center gap-2.5">
                  <span className="w-4 h-4 rounded bg-slide-accent inline-block" />
                  <span>Pais (3 000 Kz/aluno)</span>
                </div>
                <div className="flex items-center gap-2.5">
                  <span className="w-4 h-4 rounded bg-white inline-block" />
                  <span>Escola (33 000 Kz/motorista)</span>
                </div>
              </div>
            </div>
          </div>
        </div>
      </Frame>
    ),
  },
  {
    title: "Roteiro",
    render: (n) => (
      <Frame n={n}>
        <div className="px-24 pt-28">
          <div className="slide-kicker text-slide-accent mb-6">Roteiro de evolução</div>
          <h2 className="slide-title max-w-[1550px]">Do piloto escolar à rede completa em Angola.</h2>
          <div className="grid grid-cols-4 gap-8 mt-20">
            {[
              [
                "Fase 1",
                "Piloto Escolar",
                "Validação em 1 escola parceira com motoristas próprios, rotas reais em Luanda e entrega por PIN.",
                true,
              ],
              [
                "Fase 2",
                "Pagamentos & Escala",
                "Integração automática Multicaixa Express, recibos AGT certificados e expansão para 10+ colégios.",
                false,
              ],
              [
                "Fase 3",
                "Motoristas MôBus",
                "Lançamento do Serviço Completo com frota e motoristas próprios da MôBus para novas escolas.",
                false,
              ],
              [
                "Fase 4",
                "Rede Metropolitana",
                "Cobertura em toda a província de Luanda e novas províncias com telemetria e otimização de rotas.",
                false,
              ],
            ].map(([phase, heading, desc, current]) => (
              <div
                key={phase as string}
                className={`rounded-3xl p-10 min-h-[410px] border flex flex-col justify-between ${
                  current ? "bg-slide-accent/15 border-slide-accent" : "bg-slide-surface border-white/10"
                }`}
              >
                <div>
                  <span
                    className={`inline-block rounded-full px-5 py-2 text-[20px] font-bold mb-8 ${
                      current ? "bg-slide-accent text-white" : "bg-white/10 text-slide-ink"
                    }`}
                  >
                    {phase}
                  </span>
                  <div className="text-[32px] font-bold mb-5 leading-tight">{heading}</div>
                  <p className="slide-caption text-slide-dim leading-relaxed">{desc}</p>
                </div>
                <div className="h-2 rounded-full bg-white/10 overflow-hidden mt-8">
                  <div className={`h-full rounded-full ${current ? "w-full bg-slide-accent" : "w-1/3 bg-white/25"}`} />
                </div>
              </div>
            ))}
          </div>
        </div>
      </Frame>
    ),
  },
  {
    title: "Próximos passos e contacto",
    render: (n) => (
      <Frame n={n}>
        <div className="px-24 pt-24">
          <div className="slide-kicker text-slide-accent mb-6">Próximos passos</div>
          <h2 className="slide-title-lg max-w-[1550px]">
            Começar com uma escola. <span className="text-slide-accent">Escalar com segurança.</span>
          </h2>
          <div className="grid grid-cols-2 gap-10 mt-14">
            <div className="rounded-3xl bg-slide-surface border border-white/10 p-12">
              <div className="text-[22px] font-bold uppercase tracking-wider text-slide-accent mb-4">Para Escolas</div>
              <div className="text-[34px] font-bold mb-4">Piloto imediato com a sua frota</div>
              <p className="slide-body text-slide-dim">
                Onboarding dos seus motoristas e alunos em menos de 48h · 33 000 Kz/mês por motorista e 3 000 Kz/mês por aluno.
              </p>
            </div>
            <div className="rounded-3xl bg-slide-surface border border-white/10 p-12">
              <div className="text-[22px] font-bold uppercase tracking-wider text-slide-ok mb-4">Para Investidores</div>
              <div className="text-[34px] font-bold mb-4">Software B2B2C pronto a escalar</div>
              <p className="slide-body text-slide-dim">
                Plataforma completa em produção, arquitetura multi-escola e receita recorrente dupla com baixa necessidade de capital inicial.
              </p>
            </div>
          </div>
          <div className="mt-12 rounded-3xl bg-black border border-white/15 px-10 py-7 flex items-center justify-between">
            <div className="flex items-center gap-5">
              <img src="/mobus-logo-1024.png" alt="MôBus" className="w-16 h-16 rounded-2xl object-contain bg-black" />
              <div>
                <div className="text-[28px] font-bold text-white">Fale com a equipa MôBus</div>
                <div className="text-[22px] text-slide-dim">comercial@mobuss.ao · +244 923 000 000 · Luanda, Angola</div>
              </div>
            </div>
            <Pill>Agendar Demonstração</Pill>
          </div>
        </div>
      </Frame>
    ),
  },
];

/* ---------- deck shell ---------- */
function Scaled({ children }: { children: ReactNode }) {
  const ref = useRef<HTMLDivElement>(null);
  const [scale, setScale] = useState(0.5);

  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    const update = () => {
      setScale(Math.min(el.clientWidth / 1920, el.clientHeight / 1080));
    };
    update();
    const ro = new ResizeObserver(update);
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  return (
    <div ref={ref} className="relative w-full h-full overflow-hidden">
      <div
        className="absolute left-1/2 top-1/2"
        style={{
          width: 1920,
          height: 1080,
          marginLeft: -960,
          marginTop: -540,
          transform: `scale(${scale})`,
          transformOrigin: "center center",
        }}
      >
        {children}
      </div>
    </div>
  );
}

export function DeckView({ onNavigate, initialSlide = 1 }: DeckViewProps) {
  const [slide, setSlide] = useState(initialSlide);
  const [downloadingPptx, setDownloadingPptx] = useState(false);
  const idx = Math.min(Math.max(slide - 1, 0), SLIDES.length - 1);

  const handleDownloadPptx = useCallback(async () => {
    if (downloadingPptx) return;
    setDownloadingPptx(true);
    try {
      await downloadDeckPptx();
    } finally {
      setDownloadingPptx(false);
    }
  }, [downloadingPptx]);

  const go = useCallback(
    (d: number) => {
      setSlide((prev) => Math.min(Math.max(prev + d, 1), SLIDES.length));
    },
    []
  );

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (["ArrowRight", " ", "PageDown"].includes(e.key)) {
        e.preventDefault();
        go(1);
      }
      if (["ArrowLeft", "PageUp"].includes(e.key)) {
        e.preventDefault();
        go(-1);
      }
      if (e.key === "f" || e.key === "F5") {
        e.preventDefault();
        document.documentElement.requestFullscreen?.();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [go]);

  const touchX = useRef<number | null>(null);

  return (
    <div
      className="h-screen w-screen bg-slide-paper-ink flex flex-col overflow-hidden"
      onTouchStart={(e) => (touchX.current = e.touches[0]!.clientX)}
      onTouchEnd={(e) => {
        if (touchX.current == null) return;
        const dx = e.changedTouches[0]!.clientX - touchX.current;
        if (Math.abs(dx) > 50) go(dx < 0 ? 1 : -1);
        touchX.current = null;
      }}
    >
      {/* Top quick navigation */}
      <header className="px-6 py-2.5 bg-slide-bg flex items-center justify-between border-b border-slide-surface text-xs z-20">
        <div className="flex items-center gap-3">
          <img
            src="/mobus-logo-1024.png"
            alt="MôBus Logo"
            className="w-7 h-7 rounded-lg object-contain bg-black p-0.5 border border-white/10 shrink-0"
          />
          <span className="font-bold text-slide-accent">MôBus Pitch Deck</span>
          <span className="text-slide-dim">· {SLIDES[idx]!.title}</span>
        </div>
        <div className="flex items-center gap-3">
          <button
            type="button"
            onClick={() => void handleDownloadPptx()}
            disabled={downloadingPptx}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-slide-surface text-slide-ink hover:bg-white/10 transition cursor-pointer font-semibold whitespace-nowrap shrink-0 border border-white/10 disabled:opacity-50"
            title="Transferir apresentação editável em formato PowerPoint (.pptx)"
          >
            <Download className="w-3.5 h-3.5 text-slide-accent" />
            <span>{downloadingPptx ? "A gerar PowerPoint..." : "Transferir PowerPoint (.pptx)"}</span>
          </button>
          <button
            onClick={() => onNavigate("mockup")}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-slide-surface text-slide-ink hover:bg-white/10 transition cursor-pointer font-semibold whitespace-nowrap shrink-0"
          >
            <Smartphone className="w-3.5 h-3.5" />
            <span>Abrir Simulador Telemóvel</span>
          </button>
          <button
            onClick={() => onNavigate("admin")}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-slide-accent text-slide-accent-ink hover:opacity-90 transition cursor-pointer font-semibold whitespace-nowrap shrink-0"
          >
            <Monitor className="w-3.5 h-3.5" />
            <span>Abrir Painel Admin</span>
          </button>
        </div>
      </header>

      {/* Slide Canvas */}
      <div className="flex-1 min-h-0 relative">
        <Scaled>{SLIDES[idx]!.render(idx + 1)}</Scaled>
      </div>

      {/* Deck Controls Bar */}
      <footer className="flex items-center justify-center gap-3 py-3 text-sm text-slide-dim bg-slide-bg/95 border-t border-slide-surface z-20">
        <button
          onClick={() => go(-1)}
          disabled={idx === 0}
          className="rounded-full px-4 py-1.5 bg-slide-surface hover:bg-slide-line/40 text-slide-ink disabled:opacity-30 cursor-pointer transition"
        >
          ← Anterior
        </button>
        <span className="font-mono text-slide-ink font-semibold">
          {idx + 1} / {SLIDES.length}
        </span>
        <button
          onClick={() => go(1)}
          disabled={idx === SLIDES.length - 1}
          className="rounded-full px-4 py-1.5 bg-slide-surface hover:bg-slide-line/40 text-slide-ink disabled:opacity-30 cursor-pointer transition"
        >
          Seguinte →
        </button>
        <button
          onClick={() => {
            if (!document.fullscreenElement) {
              document.documentElement.requestFullscreen?.();
            } else {
              document.exitFullscreen?.();
            }
          }}
          className="rounded-full px-4 py-1.5 bg-slide-accent text-slide-accent-ink font-semibold hover:opacity-90 transition cursor-pointer"
        >
          Tela Cheia (F)
        </button>
      </footer>
    </div>
  );
}
