import type PptxGenJS from "pptxgenjs";

const COLORS = {
  bg: "09090B",
  black: "000000",
  surface: "14151A",
  ink: "FAFAFA",
  dim: "A1A1AA",
  accent: "E11D2E",
  accentSoft: "2A0B10",
  accentInk: "FFFFFF",
  ok: "16A34A",
  amber: "F59E0B",
  paper: "FFFFFF",
  paperInk: "09090B",
  line: "E4E4E7",
  borderSubtle: "27272A",
  mutedDark: "71717A",
};

const FONT_HEADING = "Arial";
const FONT_BODY = "Arial";

async function loadLogoBase64(): Promise<string | null> {
  try {
    const res = await fetch("/mobus-logo-1024.png");
    if (!res.ok) return null;
    const blob = await res.blob();
    return await new Promise<string>((resolve, reject) => {
      const reader = new FileReader();
      reader.onloadend = () => {
        if (typeof reader.result === "string") {
          resolve(reader.result);
        } else {
          reject(new Error("Invalid image data"));
        }
      };
      reader.onerror = () => reject(new Error("Failed to read logo"));
      reader.readAsDataURL(blob);
    });
  } catch {
    return null;
  }
}

function addFooter(slide: PptxGenJS.Slide, page: number, total: number) {
  slide.addText("MôBus Angola", {
    x: 0.75,
    y: 6.95,
    w: 4.5,
    h: 0.32,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
  });
  slide.addText(`${page} / ${total}`, {
    x: 10.58,
    y: 6.95,
    w: 2.0,
    h: 0.32,
    fontFace: FONT_BODY,
    fontSize: 12,
    color: COLORS.dim,
    align: "right",
  });
}

function addMapCard(
  slide: PptxGenJS.Slide,
  ShapeType: typeof PptxGenJS.ShapeType,
  x: number,
  y: number,
  w: number,
  h: number
) {
  slide.addShape(ShapeType.roundRect, {
    x,
    y,
    w,
    h,
    rectRadius: 0.08,
    fill: { color: COLORS.line },
    line: { color: COLORS.line, pt: 0 },
  });

  slide.addShape(ShapeType.line, {
    x: x + 0.05,
    y: y + h * 0.28,
    w: w - 0.1,
    h: 0,
    line: { color: COLORS.paper, pt: 3 },
  });
  slide.addShape(ShapeType.line, {
    x: x + 0.05,
    y: y + h * 0.68,
    w: w - 0.1,
    h: 0,
    line: { color: COLORS.paper, pt: 3 },
  });
  slide.addShape(ShapeType.line, {
    x: x + w * 0.32,
    y: y + 0.05,
    w: 0,
    h: h - 0.1,
    line: { color: COLORS.paper, pt: 3 },
  });
  slide.addShape(ShapeType.line, {
    x: x + w * 0.7,
    y: y + 0.05,
    w: 0,
    h: h - 0.1,
    line: { color: COLORS.paper, pt: 3 },
  });

  slide.addShape(ShapeType.line, {
    x: x + w * 0.15,
    y: y + h * 0.15,
    w: w * 0.72,
    h: h * 0.68,
    flipV: true,
    line: { color: COLORS.accent, pt: 2.5, dashType: "dash" },
  });

  slide.addShape(ShapeType.ellipse, {
    x: x + w * 0.43,
    y: y + h * 0.4,
    w: 0.42,
    h: 0.42,
    fill: { color: COLORS.accent },
    line: { color: COLORS.paper, pt: 2 },
  });
  slide.addText("BUS", {
    x: x + w * 0.43,
    y: y + h * 0.4,
    w: 0.42,
    h: 0.42,
    fontFace: FONT_BODY,
    fontSize: 7,
    bold: true,
    color: COLORS.paper,
    align: "center",
    valign: "middle",
  });

  slide.addShape(ShapeType.ellipse, {
    x: x + w * 0.8,
    y: y + h * 0.1,
    w: 0.24,
    h: 0.24,
    fill: { color: COLORS.paperInk },
    line: { color: COLORS.paper, pt: 2 },
  });
}

export async function downloadDeckPptx(): Promise<void> {
  const PptxModule = await import("pptxgenjs");
  const PptxGen = PptxModule.default;
  const pptx = new PptxGen();

  pptx.layout = "LAYOUT_WIDE"; // 13.333" x 7.5"
  pptx.title = "MôBus — Apresentação Escolas & Investidores";
  pptx.subject = "Plataforma de Transporte Escolar Seguro em Luanda";
  pptx.company = "MôBus Angola";
  pptx.author = "MôBus";

  const ShapeType = pptx.ShapeType;
  const ChartType = pptx.ChartType;
  const logoData = await loadLogoBase64();
  const totalSlides = 11;

  // =========================================================================
  // SLIDE 1 — Cover
  // =========================================================================
  const s1 = pptx.addSlide();
  s1.background = { color: COLORS.bg };

  s1.addText("PLATAFORMA ESCOLAR · LUANDA 2026", {
    x: 0.75,
    y: 1.0,
    w: 6.2,
    h: 0.35,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s1.addText(
    [
      { text: "Cada viagem,\nvisível.\n", options: { color: COLORS.ink, bold: true } },
      { text: "Cada criança, segura.", options: { color: COLORS.accent, bold: true } },
    ],
    {
      x: 0.75,
      y: 1.6,
      w: 6.3,
      h: 2.75,
      fontFace: FONT_HEADING,
      fontSize: 40,
      lineSpacingMultiple: 1.05,
      valign: "top",
    }
  );

  s1.addText(
    "A MôBus equipa colégios com frota própria, motoristas e encarregados de educação com rastreio ao vivo e entrega validada por PIN.",
    {
      x: 0.75,
      y: 4.55,
      w: 6.2,
      h: 1.45,
      fontFace: FONT_BODY,
      fontSize: 17.5,
      color: COLORS.dim,
      lineSpacingMultiple: 1.28,
      valign: "top",
    }
  );

  s1.addShape(ShapeType.roundRect, {
    x: 7.45,
    y: 1.0,
    w: 5.1,
    h: 5.1,
    rectRadius: 0.08,
    fill: { color: COLORS.black },
    line: { color: COLORS.surface, pt: 1.5 },
  });

  if (logoData) {
    s1.addImage({ data: logoData, x: 7.85, y: 1.4, w: 4.3, h: 4.3 });
  } else {
    s1.addText("MôBus", {
      x: 7.45,
      y: 2.8,
      w: 5.1,
      h: 1.2,
      fontFace: FONT_HEADING,
      fontSize: 48,
      bold: true,
      color: COLORS.accent,
      align: "center",
    });
  }
  addFooter(s1, 1, totalSlides);

  // =========================================================================
  // SLIDE 2 — O problema
  // =========================================================================
  const s2 = pptx.addSlide();
  s2.background = { color: COLORS.bg };

  s2.addText("O PROBLEMA", {
    x: 0.75,
    y: 0.85,
    w: 11.8,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s2.addText("As escolas já têm autocarros — falta controlo digital e visibilidade.", {
    x: 0.75,
    y: 1.3,
    w: 11.5,
    h: 1.25,
    fontFace: FONT_HEADING,
    fontSize: 31,
    bold: true,
    color: COLORS.ink,
    lineSpacingMultiple: 1.08,
    valign: "top",
  });

  const problemCards = [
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
  ];

  problemCards.forEach(([title, body], idx) => {
    const x = 0.75 + idx * 4.04;
    s2.addShape(ShapeType.roundRect, {
      x,
      y: 2.95,
      w: 3.74,
      h: 3.1,
      rectRadius: 0.06,
      fill: { color: COLORS.surface },
      line: { color: COLORS.borderSubtle, pt: 0.75 },
    });
    s2.addText(title, {
      x: x + 0.35,
      y: 3.3,
      w: 3.04,
      h: 0.5,
      fontFace: FONT_HEADING,
      fontSize: 20,
      bold: true,
      color: COLORS.accent,
    });
    s2.addText(body, {
      x: x + 0.35,
      y: 3.95,
      w: 3.04,
      h: 1.85,
      fontFace: FONT_BODY,
      fontSize: 15,
      color: COLORS.dim,
      lineSpacingMultiple: 1.3,
      valign: "top",
    });
  });
  addFooter(s2, 2, totalSlides);

  // =========================================================================
  // SLIDE 3 — Como funciona (schools with own drivers; clean spacing)
  // =========================================================================
  const s3 = pptx.addSlide();
  s3.background = { color: COLORS.bg };

  s3.addText("COMO FUNCIONA", {
    x: 0.75,
    y: 0.85,
    w: 11.8,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s3.addText("A escola opera a sua frota. A MôBus garante a tecnologia.", {
    x: 0.75,
    y: 1.3,
    w: 11.8,
    h: 0.9,
    fontFace: FONT_HEADING,
    fontSize: 30,
    bold: true,
    color: COLORS.ink,
  });

  const steps = [
    ["1", "A escola adere", "Ativa a conta escolar e regista os seus próprios motoristas, autocarros, rotas e alunos."],
    ["2", "O motorista conduz", "Inicia a viagem na App Motorista, partilha GPS ao vivo e regista o embarque."],
    ["3", "A escola acompanha", "Gere presenças, alertas de atraso e documentação DNVT em tempo real no portal."],
    ["4", "Os pais veem ao vivo", "Acompanham o mapa, recebem notificações instantâneas e validam a entrega com PIN."],
  ];

  steps.forEach(([num, heading, desc], idx) => {
    const x = 0.75 + idx * 3.04;
    s3.addShape(ShapeType.roundRect, {
      x,
      y: 2.5,
      w: 2.7,
      h: 3.65,
      rectRadius: 0.06,
      fill: { color: COLORS.surface },
      line: { color: COLORS.borderSubtle, pt: 0.75 },
    });
    s3.addShape(ShapeType.ellipse, {
      x: x + 0.28,
      y: 2.82,
      w: 0.6,
      h: 0.6,
      fill: { color: COLORS.accent },
      line: { color: COLORS.accent, pt: 0 },
    });
    s3.addText(num, {
      x: x + 0.28,
      y: 2.82,
      w: 0.6,
      h: 0.6,
      fontFace: FONT_HEADING,
      fontSize: 16,
      bold: true,
      color: COLORS.accentInk,
      align: "center",
      valign: "middle",
    });
    s3.addText(heading, {
      x: x + 0.28,
      y: 3.62,
      w: 2.14,
      h: 0.72,
      fontFace: FONT_HEADING,
      fontSize: 16,
      bold: true,
      color: COLORS.ink,
      lineSpacingMultiple: 1.1,
      valign: "top",
    });
    s3.addText(desc, {
      x: x + 0.28,
      y: 4.48,
      w: 2.14,
      h: 1.5,
      fontFace: FONT_BODY,
      fontSize: 13.5,
      color: COLORS.dim,
      lineSpacingMultiple: 1.28,
      valign: "top",
    });

    if (idx < 3) {
      s3.addText("→", {
        x: x + 2.7,
        y: 3.95,
        w: 0.34,
        h: 0.5,
        fontFace: FONT_HEADING,
        fontSize: 20,
        bold: true,
        color: COLORS.accent,
        align: "center",
        valign: "middle",
      });
    }
  });
  addFooter(s3, 3, totalSlides);

  // =========================================================================
  // SLIDE 4 — App do encarregado (NO stray trailing \n bullets!)
  // =========================================================================
  const s4 = pptx.addSlide();
  s4.background = { color: COLORS.bg };

  s4.addText("APP DO ENCARREGADO", {
    x: 0.75,
    y: 1.0,
    w: 7.2,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s4.addText("Saiba exatamente onde está o autocarro.", {
    x: 0.75,
    y: 1.45,
    w: 7.3,
    h: 1.35,
    fontFace: FONT_HEADING,
    fontSize: 32,
    bold: true,
    color: COLORS.ink,
    lineSpacingMultiple: 1.08,
    valign: "top",
  });

  s4.addText(
    [
      { text: "Localização do autocarro ao vivo no mapa de Luanda", options: { bullet: true } },
      { text: "Identificação do motorista e matrícula atribuída pela escola", options: { bullet: true } },
      { text: "Alertas automáticos de embarque, aproximação e entrega", options: { bullet: true } },
      { text: "PIN pessoal de entrega segura e botão SOS direto", options: { bullet: true } },
    ],
    {
      x: 0.75,
      y: 3.05,
      w: 7.3,
      h: 3.1,
      fontFace: FONT_BODY,
      fontSize: 17,
      color: COLORS.dim,
      paraSpaceAfter: 14,
      valign: "top",
    }
  );

  const p4x = 8.7;
  const p4y = 0.65;
  const p4w = 3.65;
  const p4h = 6.05;
  s4.addShape(ShapeType.roundRect, {
    x: p4x,
    y: p4y,
    w: p4w,
    h: p4h,
    rectRadius: 0.09,
    fill: { color: COLORS.surface },
    line: { color: COLORS.borderSubtle, pt: 1.5 },
  });
  s4.addShape(ShapeType.roundRect, {
    x: p4x + 0.14,
    y: p4y + 0.14,
    w: p4w - 0.28,
    h: p4h - 0.28,
    rectRadius: 0.07,
    fill: { color: COLORS.paper },
    line: { color: COLORS.paper, pt: 0 },
  });
  s4.addShape(ShapeType.roundRect, {
    x: p4x + p4w / 2 - 0.45,
    y: p4y + 0.22,
    w: 0.9,
    h: 0.2,
    rectRadius: 0.5,
    fill: { color: COLORS.paperInk },
    line: { color: COLORS.paperInk, pt: 0 },
  });

  s4.addText("Bom dia, Sra. Luísa", {
    x: p4x + 0.3,
    y: p4y + 0.58,
    w: 3.05,
    h: 0.25,
    fontFace: FONT_BODY,
    fontSize: 10,
    bold: true,
    color: COLORS.mutedDark,
  });
  s4.addText("Autocarro da Maria", {
    x: p4x + 0.3,
    y: p4y + 0.82,
    w: 3.05,
    h: 0.35,
    fontFace: FONT_HEADING,
    fontSize: 16,
    bold: true,
    color: COLORS.paperInk,
  });

  addMapCard(s4, ShapeType, p4x + 0.3, p4y + 1.25, 3.05, 1.95);

  s4.addShape(ShapeType.roundRect, {
    x: p4x + 0.3,
    y: p4y + 3.35,
    w: 3.05,
    h: 0.8,
    rectRadius: 0.08,
    fill: { color: COLORS.accent },
    line: { color: COLORS.accent, pt: 0 },
  });
  s4.addText(
    [
      { text: "CHEGA EM\n", options: { fontSize: 8.5, bold: true, color: "FFD6DA" } },
      { text: "6 min", options: { fontSize: 18, bold: true, color: COLORS.accentInk } },
    ],
    {
      x: p4x + 0.45,
      y: p4y + 3.43,
      w: 1.35,
      h: 0.65,
      fontFace: FONT_HEADING,
      valign: "middle",
    }
  );
  s4.addText("Paragem: Mutamba", {
    x: p4x + 1.75,
    y: p4y + 3.45,
    w: 1.45,
    h: 0.6,
    fontFace: FONT_BODY,
    fontSize: 10,
    bold: true,
    color: COLORS.accentInk,
    align: "right",
    valign: "middle",
  });

  s4.addShape(ShapeType.roundRect, {
    x: p4x + 0.3,
    y: p4y + 4.3,
    w: 3.05,
    h: 0.72,
    rectRadius: 0.08,
    fill: { color: COLORS.paper },
    line: { color: COLORS.line, pt: 1 },
  });
  s4.addShape(ShapeType.ellipse, {
    x: p4x + 0.42,
    y: p4y + 4.44,
    w: 0.44,
    h: 0.44,
    fill: { color: COLORS.paperInk },
    line: { color: COLORS.paperInk, pt: 0 },
  });
  s4.addText("JM", {
    x: p4x + 0.42,
    y: p4y + 4.44,
    w: 0.44,
    h: 0.44,
    fontFace: FONT_BODY,
    fontSize: 10,
    bold: true,
    color: COLORS.paper,
    align: "center",
    valign: "middle",
  });
  s4.addText(
    [
      { text: "João Mateus\n", options: { fontSize: 11, bold: true, color: COLORS.paperInk } },
      { text: "Motorista · Autocarro 12 · LD-24-61-AB", options: { fontSize: 8.5, color: COLORS.mutedDark } },
    ],
    {
      x: p4x + 0.94,
      y: p4y + 4.36,
      w: 2.3,
      h: 0.6,
      fontFace: FONT_BODY,
      valign: "middle",
    }
  );

  s4.addShape(ShapeType.roundRect, {
    x: p4x + 0.3,
    y: p4y + 5.16,
    w: 3.05,
    h: 0.45,
    rectRadius: 0.08,
    fill: { color: "F4F4F5" },
    line: { color: COLORS.line, pt: 0.5 },
  });
  s4.addText("✓  A Maria entrou às 07:42", {
    x: p4x + 0.42,
    y: p4y + 5.18,
    w: 2.8,
    h: 0.4,
    fontFace: FONT_BODY,
    fontSize: 10,
    bold: true,
    color: COLORS.paperInk,
    valign: "middle",
  });
  addFooter(s4, 4, totalSlides);

  // =========================================================================
  // SLIDE 5 — App do motorista (NO stray trailing \n bullets!)
  // =========================================================================
  const s5 = pptx.addSlide();
  s5.background = { color: COLORS.bg };

  const p5x = 0.85;
  const p5y = 0.65;
  const p5w = 3.65;
  const p5h = 6.05;

  s5.addShape(ShapeType.roundRect, {
    x: p5x,
    y: p5y,
    w: p5w,
    h: p5h,
    rectRadius: 0.09,
    fill: { color: COLORS.surface },
    line: { color: COLORS.borderSubtle, pt: 1.5 },
  });
  s5.addShape(ShapeType.roundRect, {
    x: p5x + 0.14,
    y: p5y + 0.14,
    w: p5w - 0.28,
    h: p5h - 0.28,
    rectRadius: 0.07,
    fill: { color: COLORS.paper },
    line: { color: COLORS.paper, pt: 0 },
  });
  s5.addShape(ShapeType.roundRect, {
    x: p5x + p5w / 2 - 0.45,
    y: p5y + 0.22,
    w: 0.9,
    h: 0.2,
    rectRadius: 0.5,
    fill: { color: COLORS.paperInk },
    line: { color: COLORS.paperInk, pt: 0 },
  });

  s5.addText("Rota A · Manhã", {
    x: p5x + 0.3,
    y: p5y + 0.58,
    w: 3.05,
    h: 0.35,
    fontFace: FONT_HEADING,
    fontSize: 17,
    bold: true,
    color: COLORS.paperInk,
  });
  s5.addText("Escola Primária do Morro Bento · 18 alunos", {
    x: p5x + 0.3,
    y: p5y + 0.92,
    w: 3.05,
    h: 0.25,
    fontFace: FONT_BODY,
    fontSize: 9.5,
    color: COLORS.mutedDark,
  });

  s5.addShape(ShapeType.roundRect, {
    x: p5x + 0.3,
    y: p5y + 1.28,
    w: 3.05,
    h: 0.55,
    rectRadius: 0.08,
    fill: { color: COLORS.ok },
    line: { color: COLORS.ok, pt: 0 },
  });
  s5.addText("● Viagem em curso", {
    x: p5x + 0.3,
    y: p5y + 1.28,
    w: 3.05,
    h: 0.55,
    fontFace: FONT_HEADING,
    fontSize: 12.5,
    bold: true,
    color: COLORS.paper,
    align: "center",
    valign: "middle",
  });

  const driverStudents: Array<[string, boolean]> = [
    ["Maria D.", true],
    ["Edson M.", true],
    ["Ana K.", false],
    ["Bruno N.", false],
    ["Sofia P.", false],
  ];

  driverStudents.forEach(([name, onBoard], idx) => {
    const ry = p5y + 2.0 + idx * 0.58;
    s5.addText(name, {
      x: p5x + 0.3,
      y: ry,
      w: 1.8,
      h: 0.42,
      fontFace: FONT_BODY,
      fontSize: 12,
      bold: true,
      color: COLORS.paperInk,
      valign: "middle",
    });
    s5.addShape(ShapeType.roundRect, {
      x: p5x + 2.35,
      y: ry + 0.06,
      w: 1.0,
      h: 0.32,
      rectRadius: 0.5,
      fill: { color: onBoard ? COLORS.ok : COLORS.line },
      line: { color: onBoard ? COLORS.ok : COLORS.line, pt: 0 },
    });
    s5.addText(onBoard ? "A bordo" : "Registar", {
      x: p5x + 2.35,
      y: ry + 0.06,
      w: 1.0,
      h: 0.32,
      fontFace: FONT_BODY,
      fontSize: 9.5,
      bold: true,
      color: onBoard ? COLORS.paper : COLORS.paperInk,
      align: "center",
      valign: "middle",
    });
    s5.addShape(ShapeType.line, {
      x: p5x + 0.3,
      y: ry + 0.5,
      w: 3.05,
      h: 0,
      line: { color: COLORS.line, pt: 0.75 },
    });
  });

  s5.addShape(ShapeType.roundRect, {
    x: p5x + 0.3,
    y: p5y + 5.05,
    w: 3.05,
    h: 0.56,
    rectRadius: 0.08,
    fill: { color: COLORS.paperInk },
    line: { color: COLORS.paperInk, pt: 0 },
  });
  s5.addText("Próxima paragem · 2 min", {
    x: p5x + 0.3,
    y: p5y + 5.05,
    w: 3.05,
    h: 0.56,
    fontFace: FONT_HEADING,
    fontSize: 12,
    bold: true,
    color: COLORS.paper,
    align: "center",
    valign: "middle",
  });

  s5.addText("APP DO MOTORISTA", {
    x: 5.2,
    y: 1.15,
    w: 7.3,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s5.addText("Tão simples que se usa num semáforo.", {
    x: 5.2,
    y: 1.6,
    w: 7.3,
    h: 1.35,
    fontFace: FONT_HEADING,
    fontSize: 32,
    bold: true,
    color: COLORS.ink,
    lineSpacingMultiple: 1.08,
    valign: "top",
  });

  s5.addText(
    [
      { text: "Iniciar viagem com partilha automática de GPS e fila offline", options: { bullet: true } },
      { text: "Um toque no embarque e validação por PIN na entrega", options: { bullet: true } },
      { text: "Reportar trânsito ou incidentes à escola e aos encarregados", options: { bullet: true } },
      { text: "Varredura final obrigatória de autocarro vazio", options: { bullet: true } },
    ],
    {
      x: 5.2,
      y: 3.15,
      w: 7.3,
      h: 3.0,
      fontFace: FONT_BODY,
      fontSize: 17,
      color: COLORS.dim,
      paraSpaceAfter: 14,
      valign: "top",
    }
  );
  addFooter(s5, 5, totalSlides);

  // =========================================================================
  // SLIDE 6 — Painel da escola e administração
  // =========================================================================
  const s6 = pptx.addSlide();
  s6.background = { color: COLORS.bg };

  s6.addText("PAINEL DA ESCOLA E CENTRAL MÔBUS", {
    x: 0.75,
    y: 0.75,
    w: 11.8,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s6.addText("Motoristas, viaturas, rotas e relatórios num só lugar.", {
    x: 0.75,
    y: 1.15,
    w: 11.8,
    h: 0.75,
    fontFace: FONT_HEADING,
    fontSize: 30,
    bold: true,
    color: COLORS.ink,
  });

  const dX = 0.75;
  const dY = 2.05;
  const dW = 11.83;
  const dH = 4.55;

  s6.addShape(ShapeType.roundRect, {
    x: dX,
    y: dY,
    w: dW,
    h: dH,
    rectRadius: 0.05,
    fill: { color: COLORS.paper },
    line: { color: COLORS.paper, pt: 0 },
  });

  const navItems = ["Resumo", "Alunos", "Motoristas", "Veículos", "Rotas & Horários", "Relatórios"];
  navItems.forEach((label, idx) => {
    const ny = dY + 0.42 + idx * 0.56;
    const active = idx === 2;
    if (active) {
      s6.addShape(ShapeType.roundRect, {
        x: dX + 0.35,
        y: ny,
        w: 2.05,
        h: 0.45,
        rectRadius: 0.08,
        fill: { color: COLORS.accent },
        line: { color: COLORS.accent, pt: 0 },
      });
    }
    s6.addText(label, {
      x: dX + 0.48,
      y: ny,
      w: 1.85,
      h: 0.45,
      fontFace: FONT_BODY,
      fontSize: 13,
      bold: true,
      color: active ? COLORS.accentInk : COLORS.paperInk,
      valign: "middle",
    });
  });

  s6.addText("Escolas & Frota Ativa", {
    x: dX + 2.75,
    y: dY + 0.4,
    w: 4.5,
    h: 0.42,
    fontFace: FONT_HEADING,
    fontSize: 17,
    bold: true,
    color: COLORS.paperInk,
  });

  const contracts: Array<[string, string, string]> = [
    ["Escola Primária do Morro Bento", "Ativo", "4 motoristas"],
    ["Colégio São Paulo (Maianga)", "Ativo", "2 motoristas"],
    ["Colégio São Francisco de Assis", "Pedido", "3 motoristas"],
    ["Complexo Escolar do Kilamba", "Em análise", "3 motoristas"],
  ];

  contracts.forEach(([schoolName, status, drivers], idx) => {
    const ry = dY + 1.0 + idx * 0.78;
    s6.addText(schoolName, {
      x: dX + 2.75,
      y: ry,
      w: 2.65,
      h: 0.48,
      fontFace: FONT_BODY,
      fontSize: 11.5,
      bold: true,
      color: COLORS.paperInk,
      valign: "middle",
    });
    s6.addText(drivers, {
      x: dX + 5.42,
      y: ry,
      w: 1.25,
      h: 0.48,
      fontFace: FONT_BODY,
      fontSize: 11,
      color: COLORS.mutedDark,
      align: "center",
      valign: "middle",
    });
    const isOk = status === "Ativo";
    s6.addShape(ShapeType.roundRect, {
      x: dX + 6.72,
      y: ry + 0.06,
      w: 1.15,
      h: 0.36,
      rectRadius: 0.5,
      fill: { color: isOk ? COLORS.ok : COLORS.accent },
      line: { color: isOk ? COLORS.ok : COLORS.accent, pt: 0 },
    });
    s6.addText(status, {
      x: dX + 6.72,
      y: ry + 0.06,
      w: 1.15,
      h: 0.36,
      fontFace: FONT_BODY,
      fontSize: 10,
      bold: true,
      color: COLORS.accentInk,
      align: "center",
      valign: "middle",
    });
    s6.addShape(ShapeType.line, {
      x: dX + 2.75,
      y: ry + 0.62,
      w: 5.12,
      h: 0,
      line: { color: COLORS.line, pt: 0.75 },
    });
  });

  s6.addText("Frota ao vivo", {
    x: dX + 8.2,
    y: dY + 0.4,
    w: 3.25,
    h: 0.42,
    fontFace: FONT_HEADING,
    fontSize: 17,
    bold: true,
    color: COLORS.paperInk,
  });
  addMapCard(s6, ShapeType, dX + 8.2, dY + 0.95, 3.25, 3.15);
  addFooter(s6, 6, totalSlides);

  // =========================================================================
  // SLIDE 7 — Viagem segura (Trip states diagram from spec)
  // =========================================================================
  const s7 = pptx.addSlide();
  s7.background = { color: COLORS.bg };

  s7.addText("SEGURANÇA EM CADA ETAPA", {
    x: 0.75,
    y: 0.8,
    w: 11.8,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s7.addText("Fluxo auditado do início ao fim da viagem.", {
    x: 0.75,
    y: 1.2,
    w: 11.8,
    h: 0.75,
    fontFace: FONT_HEADING,
    fontSize: 31,
    bold: true,
    color: COLORS.ink,
  });

  const tripStates = [
    ["1", "Agendada", "Motorista, viatura e lista de alunos atribuídos pela escola."],
    ["2", "Embarque", "Confirmação individual de subida com hora registada."],
    ["3", "Na Escola", "Chegada validada por GPS e atualização na secretaria."],
    ["4", "Entrega PIN", "Código de 4 dígitos validado no servidor antes da saída."],
    ["5", "Concluída", "Varredura de autocarro vazio e histórico fechado."],
  ];

  tripStates.forEach(([num, title, desc], idx) => {
    const x = 0.75 + idx * 2.42;
    const isPin = idx === 3;
    const isDone = idx === 4;
    s7.addShape(ShapeType.roundRect, {
      x,
      y: 2.25,
      w: 2.12,
      h: 2.75,
      rectRadius: 0.06,
      fill: { color: isPin ? COLORS.accentSoft : COLORS.surface },
      line: { color: isPin ? COLORS.accent : COLORS.borderSubtle, pt: isPin ? 1.5 : 0.75 },
    });
    s7.addShape(ShapeType.ellipse, {
      x: x + 0.22,
      y: 2.48,
      w: 0.5,
      h: 0.5,
      fill: { color: isDone ? COLORS.ok : COLORS.accent },
      line: { color: isDone ? COLORS.ok : COLORS.accent, pt: 0 },
    });
    s7.addText(num, {
      x: x + 0.22,
      y: 2.48,
      w: 0.5,
      h: 0.5,
      fontFace: FONT_HEADING,
      fontSize: 14,
      bold: true,
      color: COLORS.paper,
      align: "center",
      valign: "middle",
    });
    s7.addText(title, {
      x: x + 0.22,
      y: 3.12,
      w: 1.68,
      h: 0.45,
      fontFace: FONT_HEADING,
      fontSize: 16,
      bold: true,
      color: COLORS.ink,
    });
    s7.addText(desc, {
      x: x + 0.22,
      y: 3.65,
      w: 1.68,
      h: 1.15,
      fontFace: FONT_BODY,
      fontSize: 12,
      color: COLORS.dim,
      lineSpacingMultiple: 1.25,
      valign: "top",
    });

    if (idx < 4) {
      s7.addText("→", {
        x: x + 2.12,
        y: 3.35,
        w: 0.3,
        h: 0.45,
        fontFace: FONT_HEADING,
        fontSize: 18,
        bold: true,
        color: COLORS.accent,
        align: "center",
        valign: "middle",
      });
    }
  });

  const secPillars = [
    "PIN de entrega com bloqueio contra tentativas falhadas no servidor",
    "Notificações instantâneas aos encarregados em embarque e entrega",
    "Registo de auditoria imutável de acessos, viagens e ocorrências",
  ];
  secPillars.forEach((text, idx) => {
    const x = 0.75 + idx * 4.04;
    s7.addShape(ShapeType.roundRect, {
      x,
      y: 5.35,
      w: 3.74,
      h: 1.15,
      rectRadius: 0.06,
      fill: { color: COLORS.surface },
      line: { color: COLORS.borderSubtle, pt: 0.75 },
    });
    s7.addText(`✓  ${text}`, {
      x: x + 0.24,
      y: 5.45,
      w: 3.26,
      h: 0.95,
      fontFace: FONT_BODY,
      fontSize: 12.5,
      bold: true,
      color: COLORS.ink,
      lineSpacingMultiple: 1.25,
      valign: "middle",
    });
  });
  addFooter(s7, 7, totalSlides);

  // =========================================================================
  // SLIDE 8 — Quem faz o quê (Editable Native PowerPoint Bar Chart!)
  // =========================================================================
  const s8 = pptx.addSlide();
  s8.background = { color: COLORS.bg };

  s8.addText("PERMISSÕES E PERFIS (RBAC)", {
    x: 0.75,
    y: 0.75,
    w: 11.8,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s8.addText("Cada utilizador vê apenas o que precisa.", {
    x: 0.75,
    y: 1.15,
    w: 11.8,
    h: 0.75,
    fontFace: FONT_HEADING,
    fontSize: 31,
    bold: true,
    color: COLORS.ink,
  });

  const roleDetails: Array<[string, string, string]> = [
    ["Encarregado", "5 módulos", "Mapa ao vivo · Alertas em tempo real · PIN pessoal · Recibos PDF · SOS"],
    ["Motorista", "6 módulos", "Início de viagem · GPS + fila offline · Embarque · Validação PIN · Ocorrências · Varredura final"],
    ["Escola", "7 módulos", "Alunos & pais · Motoristas próprios · Viaturas próprias · Rotas · Mapa · Pedidos · CSV"],
    ["Equipa MôBus", "8 módulos", "Operação global · Contratos & faturação · Frota · SOS · Auditoria · Tarifário · Relatórios"],
  ];

  roleDetails.forEach(([role, countLabel, detail], idx) => {
    const ry = 2.1 + idx * 1.15;
    s8.addShape(ShapeType.roundRect, {
      x: 0.75,
      y: ry,
      w: 6.1,
      h: 1.0,
      rectRadius: 0.06,
      fill: { color: COLORS.surface },
      line: { color: COLORS.borderSubtle, pt: 0.75 },
    });
    s8.addText(role, {
      x: 0.98,
      y: ry + 0.12,
      w: 3.5,
      h: 0.32,
      fontFace: FONT_HEADING,
      fontSize: 15,
      bold: true,
      color: COLORS.ink,
    });
    s8.addText(countLabel, {
      x: 4.95,
      y: ry + 0.12,
      w: 1.65,
      h: 0.32,
      fontFace: FONT_BODY,
      fontSize: 13,
      bold: true,
      color: COLORS.accent,
      align: "right",
    });
    s8.addText(detail, {
      x: 0.98,
      y: ry + 0.46,
      w: 5.65,
      h: 0.44,
      fontFace: FONT_BODY,
      fontSize: 11,
      color: COLORS.dim,
      valign: "top",
    });
  });

  s8.addShape(ShapeType.roundRect, {
    x: 7.15,
    y: 2.1,
    w: 5.43,
    h: 4.45,
    rectRadius: 0.06,
    fill: { color: COLORS.surface },
    line: { color: COLORS.borderSubtle, pt: 0.75 },
  });

  s8.addChart(
    ChartType.bar,
    [
      {
        name: "Módulos Ativos",
        labels: ["Encarregado", "Motorista", "Escola", "Equipa MôBus"],
        values: [5, 6, 7, 8],
      },
    ],
    {
      x: 7.35,
      y: 2.28,
      w: 5.03,
      h: 3.7,
      barDir: "bar",
      showTitle: true,
      title: "Funcionalidades por Perfil (Editável)",
      titleColor: COLORS.ink,
      titleFontFace: FONT_HEADING,
      titleFontSize: 14,
      titleBold: true,
      showLegend: false,
      showValue: true,
      dataLabelColor: COLORS.ink,
      dataLabelFontBold: true,
      dataLabelFontSize: 12,
      chartColors: [COLORS.accent],
      catAxisLabelColor: COLORS.ink,
      catAxisLabelFontSize: 11,
      valAxisLabelColor: COLORS.dim,
      valAxisLabelFontSize: 10,
      valAxisMinVal: 0,
      valAxisMaxVal: 10,
      catGridLine: { style: "none" },
      valGridLine: { color: COLORS.borderSubtle, style: "dash", size: 0.5 },
      plotArea: { fill: { color: COLORS.surface } },
    }
  );

  s8.addText("Isolamento rigoroso por escola e por educando vinculado", {
    x: 7.35,
    y: 6.1,
    w: 5.03,
    h: 0.35,
    fontFace: FONT_BODY,
    fontSize: 11,
    color: COLORS.ok,
    bold: true,
    align: "center",
  });
  addFooter(s8, 8, totalSlides);

  // =========================================================================
  // SLIDE 9 — Modelo de negócio & Receita por escola (Editable Stacked Chart!)
  // =========================================================================
  const s9 = pptx.addSlide();
  s9.background = { color: COLORS.bg };

  s9.addText("MODELO DE NEGÓCIO · ESCOLAS & INVESTIDORES", {
    x: 0.75,
    y: 0.75,
    w: 11.8,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s9.addText("Receita recorrente dupla: Escola + Encarregados.", {
    x: 0.75,
    y: 1.15,
    w: 11.8,
    h: 0.75,
    fontFace: FONT_HEADING,
    fontSize: 31,
    bold: true,
    color: COLORS.ink,
  });

  // Left pricing boxes
  s9.addShape(ShapeType.roundRect, {
    x: 0.75,
    y: 2.1,
    w: 5.5,
    h: 1.65,
    rectRadius: 0.06,
    fill: { color: COLORS.surface },
    line: { color: COLORS.accent, pt: 1.25 },
  });
  s9.addText("PAGO PELA ESCOLA (SOFTWARE)", {
    x: 1.0,
    y: 2.25,
    w: 5.0,
    h: 0.25,
    fontFace: FONT_BODY,
    fontSize: 10.5,
    bold: true,
    color: COLORS.accent,
  });
  s9.addText("33 000 Kz / mês", {
    x: 1.0,
    y: 2.52,
    w: 5.0,
    h: 0.5,
    fontFace: FONT_HEADING,
    fontSize: 26,
    bold: true,
    color: COLORS.ink,
  });
  s9.addText("Por motorista / autocarro na App Motorista + portal de gestão escolar.", {
    x: 1.0,
    y: 3.1,
    w: 5.0,
    h: 0.5,
    fontFace: FONT_BODY,
    fontSize: 12.5,
    color: COLORS.dim,
  });

  s9.addShape(ShapeType.roundRect, {
    x: 0.75,
    y: 3.92,
    w: 5.5,
    h: 1.65,
    rectRadius: 0.06,
    fill: { color: COLORS.surface },
    line: { color: COLORS.borderSubtle, pt: 0.75 },
  });
  s9.addText("PAGO PELOS ENCARREGADOS", {
    x: 1.0,
    y: 4.07,
    w: 5.0,
    h: 0.25,
    fontFace: FONT_BODY,
    fontSize: 10.5,
    bold: true,
    color: COLORS.ok,
  });
  s9.addText("3 000 Kz / mês", {
    x: 1.0,
    y: 4.34,
    w: 5.0,
    h: 0.5,
    fontFace: FONT_HEADING,
    fontSize: 26,
    bold: true,
    color: COLORS.ink,
  });
  s9.addText("Por educando inscrito · rastreio ao vivo, notificações e entrega por PIN.", {
    x: 1.0,
    y: 4.92,
    w: 5.0,
    h: 0.5,
    fontFace: FONT_BODY,
    fontSize: 12.5,
    color: COLORS.dim,
  });

  s9.addShape(ShapeType.roundRect, {
    x: 0.75,
    y: 5.74,
    w: 5.5,
    h: 0.85,
    rectRadius: 0.06,
    fill: { color: COLORS.black },
    line: { color: COLORS.borderSubtle, pt: 0.75 },
  });
  s9.addText(
    [
      { text: "Opção futura (Serviço Completo): ", options: { bold: true, color: COLORS.ink } },
      { text: "fornecimento de motoristas e frota geridos pela MôBus.", options: { color: COLORS.dim } },
    ],
    {
      x: 0.95,
      y: 5.82,
      w: 5.1,
      h: 0.7,
      fontFace: FONT_BODY,
      fontSize: 12,
      valign: "middle",
    }
  );

  // Right editable stacked column chart
  s9.addShape(ShapeType.roundRect, {
    x: 6.55,
    y: 2.1,
    w: 6.03,
    h: 4.49,
    rectRadius: 0.06,
    fill: { color: COLORS.surface },
    line: { color: COLORS.borderSubtle, pt: 0.75 },
  });

  s9.addChart(
    ChartType.bar,
    [
      {
        name: "Pais (3 000 Kz/aluno)",
        labels: ["100 alunos · 2 mot.", "300 alunos · 5 mot.", "500 alunos · 8 mot."],
        values: [300000, 900000, 1500000],
      },
      {
        name: "Escola (33 000 Kz/mot.)",
        labels: ["100 alunos · 2 mot.", "300 alunos · 5 mot.", "500 alunos · 8 mot."],
        values: [66000, 165000, 264000],
      },
    ],
    {
      x: 6.75,
      y: 2.26,
      w: 5.63,
      h: 3.85,
      barDir: "col",
      barGrouping: "stacked",
      showTitle: true,
      title: "Receita Mensal por Escola — Exemplo Ilustrativo (Kz)",
      titleColor: COLORS.ink,
      titleFontFace: FONT_HEADING,
      titleFontSize: 13.5,
      titleBold: true,
      showLegend: true,
      legendPos: "b",
      legendColor: COLORS.dim,
      legendFontSize: 10.5,
      showValue: true,
      dataLabelColor: COLORS.paper,
      dataLabelFontBold: true,
      dataLabelFontSize: 10,
      dataLabelFormatCode: "#,##0",
      chartColors: [COLORS.accent, COLORS.paper],
      catAxisLabelColor: COLORS.ink,
      catAxisLabelFontSize: 10.5,
      valAxisLabelColor: COLORS.dim,
      valAxisLabelFontSize: 9.5,
      valAxisLabelFormatCode: "#,##0",
      catGridLine: { style: "none" },
      valGridLine: { color: COLORS.borderSubtle, style: "dash", size: 0.5 },
      plotArea: { fill: { color: COLORS.surface } },
    }
  );

  s9.addText("Totais ilustrativos: 366 000 Kz · 1 065 000 Kz · 1 764 000 Kz / mês por escola", {
    x: 6.75,
    y: 6.18,
    w: 5.63,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 10.5,
    bold: true,
    color: COLORS.dim,
    align: "center",
  });
  addFooter(s9, 9, totalSlides);

  // =========================================================================
  // SLIDE 10 — Roteiro de evolução (Roadmap)
  // =========================================================================
  const s10 = pptx.addSlide();
  s10.background = { color: COLORS.bg };

  s10.addText("ROTEIRO DE EVOLUÇÃO", {
    x: 0.75,
    y: 0.85,
    w: 11.8,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s10.addText("Do piloto escolar à rede completa em Angola.", {
    x: 0.75,
    y: 1.3,
    w: 11.8,
    h: 0.85,
    fontFace: FONT_HEADING,
    fontSize: 31,
    bold: true,
    color: COLORS.ink,
  });

  const roadmap: Array<[string, string, string, boolean]> = [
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
  ];

  roadmap.forEach(([phase, title, desc, active], idx) => {
    const x = 0.75 + idx * 3.02;
    s10.addShape(ShapeType.roundRect, {
      x,
      y: 2.5,
      w: 2.78,
      h: 3.7,
      rectRadius: 0.06,
      fill: { color: active ? COLORS.accentSoft : COLORS.surface },
      line: { color: active ? COLORS.accent : COLORS.borderSubtle, pt: active ? 1.5 : 0.75 },
    });
    s10.addShape(ShapeType.roundRect, {
      x: x + 0.28,
      y: 2.82,
      w: 1.05,
      h: 0.36,
      rectRadius: 0.5,
      fill: { color: active ? COLORS.accent : COLORS.borderSubtle },
      line: { color: active ? COLORS.accent : COLORS.borderSubtle, pt: 0 },
    });
    s10.addText(phase, {
      x: x + 0.28,
      y: 2.82,
      w: 1.05,
      h: 0.36,
      fontFace: FONT_BODY,
      fontSize: 11,
      bold: true,
      color: COLORS.paper,
      align: "center",
      valign: "middle",
    });
    s10.addText(title, {
      x: x + 0.28,
      y: 3.4,
      w: 2.22,
      h: 0.7,
      fontFace: FONT_HEADING,
      fontSize: 18,
      bold: true,
      color: COLORS.ink,
      valign: "top",
    });
    s10.addText(desc, {
      x: x + 0.28,
      y: 4.18,
      w: 2.22,
      h: 1.65,
      fontFace: FONT_BODY,
      fontSize: 13,
      color: COLORS.dim,
      lineSpacingMultiple: 1.28,
      valign: "top",
    });
  });
  addFooter(s10, 10, totalSlides);

  // =========================================================================
  // SLIDE 11 — Próximos passos e contacto
  // =========================================================================
  const s11 = pptx.addSlide();
  s11.background = { color: COLORS.bg };

  s11.addText("PRÓXIMOS PASSOS", {
    x: 0.75,
    y: 0.85,
    w: 11.8,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 12,
    bold: true,
    color: COLORS.accent,
    charSpacing: 2,
  });

  s11.addText(
    [
      { text: "Começar com uma escola. ", options: { color: COLORS.ink, bold: true } },
      { text: "Escalar com segurança.", options: { color: COLORS.accent, bold: true } },
    ],
    {
      x: 0.75,
      y: 1.3,
      w: 11.8,
      h: 0.9,
      fontFace: FONT_HEADING,
      fontSize: 34,
      valign: "top",
    }
  );

  s11.addShape(ShapeType.roundRect, {
    x: 0.75,
    y: 2.45,
    w: 5.75,
    h: 2.45,
    rectRadius: 0.06,
    fill: { color: COLORS.surface },
    line: { color: COLORS.borderSubtle, pt: 0.75 },
  });
  s11.addText("PARA ESCOLAS", {
    x: 1.05,
    y: 2.7,
    w: 5.15,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 11.5,
    bold: true,
    color: COLORS.accent,
  });
  s11.addText("Piloto imediato com a sua frota", {
    x: 1.05,
    y: 3.1,
    w: 5.15,
    h: 0.45,
    fontFace: FONT_HEADING,
    fontSize: 20,
    bold: true,
    color: COLORS.ink,
  });
  s11.addText(
    "Onboarding dos seus motoristas e alunos em menos de 48h · 33 000 Kz/mês por motorista e 3 000 Kz/mês por aluno.",
    {
      x: 1.05,
      y: 3.68,
      w: 5.15,
      h: 1.0,
      fontFace: FONT_BODY,
      fontSize: 14,
      color: COLORS.dim,
      lineSpacingMultiple: 1.3,
      valign: "top",
    }
  );

  s11.addShape(ShapeType.roundRect, {
    x: 6.83,
    y: 2.45,
    w: 5.75,
    h: 2.45,
    rectRadius: 0.06,
    fill: { color: COLORS.surface },
    line: { color: COLORS.borderSubtle, pt: 0.75 },
  });
  s11.addText("PARA INVESTIDORES", {
    x: 7.13,
    y: 2.7,
    w: 5.15,
    h: 0.3,
    fontFace: FONT_BODY,
    fontSize: 11.5,
    bold: true,
    color: COLORS.ok,
  });
  s11.addText("Software B2B2C pronto a escalar", {
    x: 7.13,
    y: 3.1,
    w: 5.15,
    h: 0.45,
    fontFace: FONT_HEADING,
    fontSize: 20,
    bold: true,
    color: COLORS.ink,
  });
  s11.addText(
    "Plataforma completa em produção, arquitetura multi-escola e receita recorrente dupla com baixa necessidade de capital inicial.",
    {
      x: 7.13,
      y: 3.68,
      w: 5.15,
      h: 1.0,
      fontFace: FONT_BODY,
      fontSize: 14,
      color: COLORS.dim,
      lineSpacingMultiple: 1.3,
      valign: "top",
    }
  );

  // Bottom contact band
  s11.addShape(ShapeType.roundRect, {
    x: 0.75,
    y: 5.25,
    w: 11.83,
    h: 1.25,
    rectRadius: 0.06,
    fill: { color: COLORS.black },
    line: { color: COLORS.borderSubtle, pt: 1 },
  });

  if (logoData) {
    s11.addImage({ data: logoData, x: 1.0, y: 5.43, w: 0.88, h: 0.88 });
  }

  s11.addText(
    [
      { text: "Fale com a equipa MôBus\n", options: { fontSize: 18, bold: true, color: COLORS.ink } },
      { text: "comercial@mobuss.ao · +244 923 000 000 · Luanda, Angola", options: { fontSize: 13.5, color: COLORS.dim } },
    ],
    {
      x: logoData ? 2.08 : 1.05,
      y: 5.43,
      w: 7.3,
      h: 0.88,
      fontFace: FONT_BODY,
      valign: "middle",
    }
  );

  s11.addShape(ShapeType.roundRect, {
    x: 9.7,
    y: 5.58,
    w: 2.6,
    h: 0.56,
    rectRadius: 0.5,
    fill: { color: COLORS.accent },
    line: { color: COLORS.accent, pt: 0 },
  });
  s11.addText("Agendar Demonstração", {
    x: 9.7,
    y: 5.58,
    w: 2.6,
    h: 0.56,
    fontFace: FONT_BODY,
    fontSize: 13,
    bold: true,
    color: COLORS.accentInk,
    align: "center",
    valign: "middle",
  });
  addFooter(s11, 11, totalSlides);

  await pptx.writeFile({
    fileName: "MoBus_Apresentacao.pptx",
    compression: true,
  });
}
