import SwiftUI

struct TintaDeRelieve {
    let linea: Color
    let masa: Color
    
    let fuerza: (arriba: Double, base: Double, fondo: Double)

    init(plataforma: String, modo: ColorScheme, tema: Tema) {
        let color = Diseno.colorDePlataforma(plataforma)
        linea = modo == .dark ? .white : color
        if modo == .light {
            masa = color
            fuerza = (0.56, 0.26, 0.12)
        } else if tema.esOriginal {
            masa = color
            fuerza = (0.60, 0.24, 0.07)
        } else {
            masa = Color(red: 0.78, green: 0.85, blue: 1)
            fuerza = (0.42, 0.16, 0.05)
        }
    }

    private static let hastaElFondo: CGFloat = 185

    func relleno(arriba: CGFloat, base: CGFloat, lienzo: CGFloat) -> LinearGradient {
        let fin = base + Self.hastaElFondo
        let medio = max(0, min(1, (base - arriba) / max(fin - arriba, 1)))
        return LinearGradient(
            stops: [.init(color: masa.opacity(fuerza.arriba), location: 0),
                    .init(color: masa.opacity(fuerza.base), location: medio),
                    .init(color: masa.opacity(fuerza.fondo), location: 1)],
            startPoint: UnitPoint(x: 0.5, y: arriba / max(lienzo, 1)),
            endPoint: UnitPoint(x: 0.5, y: fin / max(lienzo, 1)))
    }
}

struct ReferenciaDeRelieve: Equatable {
    let euros: Double
    let texto: String
    
    let voz: String
}

struct RelieveCobrado: View {
    let serie: SerieCobrado
    let tinta: TintaDeRelieve
    let margen: CGFloat

    var eje: EjeDeDias?
    var referencia: ReferenciaDeRelieve?
    @Binding var elegido: Int?
    @Binding var rastreando: Bool
    
    var alSoltar: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var menosMovimiento
    @Environment(\.accessibilityReduceTransparency) private var menosTransparencia
    @State private var dibujada = false
    @State private var conReferencia = false

    private static let radioLente: CGFloat = 12
    
    static let suelo: CGFloat = 700
    
    private static let fundido: CGFloat = 26

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let r = CGRect(x: margen, y: max(Self.radioLente * 1.4, h * 0.16),
                           width: max(1, w - 2 * margen), height: 1)
            let caja = CGRect(x: r.minX, y: r.minY, width: r.width, height: max(1, h - r.minY - 2))
            let pts = puntos(en: caja)
            let bordes = conBordes(pts, ancho: w)
            let i = elegido ?? (pts.count - 1)
            let p = pts.indices.contains(i) ? pts[i] : .zero
            let lienzo = h + Self.suelo
            
            let fin = (bordes.last?.x ?? w) >= w - 1 ? w + Self.fundido : (pts.last?.x ?? w)

            ZStack(alignment: .topLeading) {
                masa(bordes, arriba: caja.minY, base: h, lienzo: lienzo)
                    .frame(width: w, height: lienzo)
                    .opacity(elegido == nil ? 1 : 0.4)
                    .mask(alignment: .topLeading) { barrido(hasta: fin, alto: lienzo) }
                if elegido != nil {
                    
                    masa(bordes, arriba: caja.minY, base: h, lienzo: lienzo)
                        .frame(width: w, height: lienzo)
                        .mask(alignment: .topLeading) {
                            Rectangle().frame(width: max(p.x, 0), height: lienzo)
                        }
                }

                if let f = referencia {
                    lineaDeReferencia(f, y: altura(f.euros, en: caja), ancho: w, curva: bordes)
                        .opacity(conReferencia ? 1 : 0)
                }

                linea(bordes, opacidad: elegido == nil ? 1 : 0.3)
                    .frame(width: w, height: h)
                    
                    .background { Color.clear.chocable(.linea(bordes)) }
                if elegido != nil {
                    linea(bordes, opacidad: 1)
                        .frame(width: w, height: h)
                        .mask(alignment: .leading) { Rectangle().frame(width: max(p.x, 0)) }
                    Capsule()
                        .fill(LinearGradient(colors: [tinta.linea.opacity(0), tinta.linea],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 2, height: max(0, h - p.y))
                        .offset(x: p.x - 1, y: p.y)
                        .transition(.opacity)
                }

                if elegido == nil && !menosMovimiento {
                    AroLatido(color: tinta.linea)
                        .position(p)
                        .opacity(dibujada ? 1 : 0)
                }
                lente
                    .position(p)
                    .scaleEffect(dibujada ? 1 : 0.01, anchor: UnitPoint(x: p.x / max(w, 1), y: p.y / max(h, 1)))
                    .animation(menosMovimiento ? nil : .spring(duration: 0.28, bounce: 0.2), value: i)
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .contentShape(.rect)
            .gesture(MantenerYDeslizar(
                alEmpezar: { q in
                    rastreando = true
                    elegir(q.x, pts: pts)
                },
                alMover: { q in elegir(q.x, pts: pts) },
                alAcabar: {
                    rastreando = false
                    alSoltar()
                    withAnimation(.snappy(duration: 0.25)) { elegido = nil }
                }))
        }
        .task(id: serie) { await dibujar() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["semana": "Cobrado semana a semana", "mes": "Cobrado mes a mes"][serie.paso]
                            ?? "Cobrado día a día")
        .accessibilityValue(valorAccesible)
        .accessibilityAdjustableAction { d in
            let ultimo = serie.puntos.count - 1
            let actual = elegido ?? ultimo
            switch d {
            case .increment: elegido = min(ultimo, actual + 1)
            case .decrement: elegido = max(0, actual - 1)
            @unknown default: break
            }
        }
    }

    private func masa(_ bordes: [CGPoint], arriba: CGFloat, base: CGFloat, lienzo: CGFloat) -> some View {
        Curva(puntos: bordes, base: lienzo, cerrada: true)
            .fill(tinta.relleno(arriba: arriba, base: base, lienzo: lienzo))
            .allowsHitTesting(false)
    }

    private func barrido(hasta fin: CGFloat, alto: CGFloat) -> some View {
        HStack(spacing: 0) {
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fundido)
        }
        .frame(width: dibujada ? max(fin, Self.fundido) : Self.fundido, height: alto)
        .offset(x: dibujada ? 0 : -Self.fundido)
    }

    private func linea(_ bordes: [CGPoint], opacidad: Double) -> some View {
        Curva(puntos: bordes, base: 0, cerrada: false)
            .trim(from: 0, to: dibujada ? 1 : 0)
            .stroke(tinta.linea.opacity(opacidad),
                    style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
    }

    @ViewBuilder
    private func lineaDeReferencia(_ f: ReferenciaDeRelieve, y: CGFloat, ancho: CGFloat,
                                   curva: [CGPoint]) -> some View {
        let sitio = Self.sitioLibre(y: y, ancho: ancho, margen: margen, curva: curva)
        PuntosDeReferencia(ancho: ancho).offset(y: y - 1)
        Text(f.texto)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Marcador.apoyo)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(width: max(0, ancho - 2 * margen), alignment: sitio.derecha ? .trailing : .leading)
            .offset(x: margen, y: sitio.encima ? y - 22 : y + 6)
            .allowsHitTesting(false)
    }

    static func sitioLibre(y: CGFloat, ancho: CGFloat, margen: CGFloat,
                           curva: [CGPoint]) -> (derecha: Bool, encima: Bool) {
        let largo: CGFloat = 56
        for (derecha, encima) in [(true, true), (false, true), (true, false), (false, false)] {
            let x0 = derecha ? ancho - margen - largo : margen
            let y0 = encima ? y - 26 : y + 4
            let marco = CGRect(x: x0, y: y0, width: largo, height: 22)
            let choca = zip(curva, curva.dropFirst()).contains { a, b in
                (0...8).contains { n in
                    let t = CGFloat(n) / 8
                    return marco.contains(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                }
            }
            if !choca { return (derecha, encima) }
        }
        return (true, true)
    }

    @ViewBuilder
    private var lente: some View {
        Group {
            if menosTransparencia {
                Circle()
                    .fill(tinta.linea)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                    .frame(width: 16, height: 16)
            } else {
                Circle()
                    .fill(.white)
                    .frame(width: 6, height: 6)
                    .shadow(color: tinta.linea, radius: 3, x: 0, y: 0)
                    .frame(width: 2 * Self.radioLente, height: 2 * Self.radioLente)
                    .glassEffect(.regular.tint(tinta.linea.opacity(0.35)), in: .circle)
            }
        }
        .scaleEffect(rastreando ? 1.35 : 1)
        .animation(.spring(duration: 0.3, bounce: 0.35), value: rastreando)
        .allowsHitTesting(false)
    }

    private var valorAccesible: String {
        let i = elegido ?? (serie.puntos.count - 1)
        guard serie.puntos.indices.contains(i) else { return "" }
        let punto = "\(serie.nombre(i)), \(Formato.euros(serie.puntos[i].euros))"
        return referencia.map { "\(punto). \($0.voz)" } ?? punto
    }

    private var ejeUsado: EjeDeDias? {
        guard let e = eje, e.casillaDe.count == serie.puntos.count else { return nil }
        return e
    }

    private var tope: Double {
        max(serie.puntos.map(\.euros).max() ?? 0, (referencia?.euros ?? 0) * 1.25, 0.01)
    }

    private func altura(_ euros: Double, en r: CGRect) -> CGFloat {
        r.maxY - r.height * CGFloat(max(euros, 0) / tope)
    }

    private func puntos(en r: CGRect) -> [CGPoint] {
        let n = serie.puntos.count
        return serie.puntos.enumerated().map { i, p in
            let x = ejeUsado.map { $0.centro($0.casillaDe[i], en: r) }
                ?? r.minX + r.width * CGFloat(i) / CGFloat(max(n - 1, 1))
            return CGPoint(x: x, y: altura(p.euros, en: r))
        }
    }

    private func conBordes(_ pts: [CGPoint], ancho: CGFloat) -> [CGPoint] {
        guard let a = pts.first, let z = pts.last else { return pts }
        let izquierda = [CGPoint(x: 0, y: a.y)] + pts
        if let e = ejeUsado, (e.casillaDe.last ?? 0) < e.casillas - 1 { return izquierda }
        return izquierda + [CGPoint(x: ancho, y: z.y)]
    }

    private func dibujar() async {
        var sin = Transaction(); sin.disablesAnimations = true
        if menosMovimiento {
            withTransaction(sin) { dibujada = true; conReferencia = true; elegido = nil }
            return
        }
        withTransaction(sin) { dibujada = false; conReferencia = false; elegido = nil }
        try? await Task.sleep(for: .milliseconds(60))
        withAnimation(.easeOut(duration: 0.9)) { dibujada = true }
        withAnimation(.smooth(duration: 0.3).delay(0.5)) { conReferencia = true }
    }

    private func elegir(_ x: CGFloat, pts: [CGPoint]) {
        guard pts.count > 1,
              let i = pts.indices.min(by: { abs(pts[$0].x - x) < abs(pts[$1].x - x) }) else { return }
        if i != elegido { elegido = i }
    }
}

private struct PuntosDeReferencia: View {
    let ancho: CGFloat

    var body: some View {
        Path { c in
            c.move(to: CGPoint(x: 4, y: 1))
            c.addLine(to: CGPoint(x: ancho, y: 1))
        }
        .stroke(Marcador.apoyo, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [0.01, 8]))
        .frame(width: ancho, height: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct RotulosDelEje: View {
    struct Rotulo: Equatable {
        let texto: String
        
        let x: CGFloat
        
        var desdeAhi = false
    }
    let rotulos: [Rotulo]
    
    var resaltado: Int?

    var body: some View {
        GeometryReader { g in
            ForEach(Array(rotulos.enumerated()), id: \.offset) { i, r in
                Text(r.texto)
                    .font(.caption.weight(i == resaltado ? .bold : .semibold))
                    .foregroundStyle(i == resaltado ? AnyShapeStyle(.primary) : AnyShapeStyle(Marcador.apoyo))
                    .fixedSize()
                    .frame(width: 0, alignment: r.desdeAhi ? .leading : .center)
                    .offset(x: g.size.width * r.x)
                    .frame(height: g.size.height)
            }
        }
        .frame(height: 30)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }
}

struct MareaDeHoy: View {
    let euros: Double
    
    let objetivo: Double
    
    let escala: Double
    
    let falta: Double
    let porEncima: Double
    let tinta: TintaDeRelieve
    let margen: CGFloat
    let enDirecto: Bool

    @Environment(\.accessibilityReduceMotion) private var menosMovimiento
    @State private var lleno = false

    private var cubierto: Bool { objetivo > 0 && falta < 0.005 }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let arriba = max(34, h * 0.12)
            let alto = max(1, h - arriba - 2)
            let tope = max(objetivo > 0 ? objetivo * 1.25 : escala * 1.25, euros, 1)
            let nivel = arriba + alto * (1 - CGFloat(lleno ? max(euros, 0) / tope : 0))
            let meta = arriba + alto * (1 - CGFloat(objetivo / tope))
            let lienzo = h + RelieveCobrado.suelo

            ZStack(alignment: .topLeading) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !enDirecto || menosMovimiento)) { t in
                    let s = enDirecto && !menosMovimiento
                        ? t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 600) : 0
                    agua(nivel: nivel, fase: s, arriba: arriba, base: h, lienzo: lienzo)
                }
                .frame(width: w, height: lienzo)
                .background(alignment: .top) {
                    Color.clear.frame(height: h)
                        .chocable(.linea([CGPoint(x: 0, y: nivel), CGPoint(x: w, y: nivel)]))
                }

                if objetivo > 0 {
                    PuntosDeReferencia(ancho: w).offset(y: meta - 1)
                    cota(nivel: nivel, meta: meta, ancho: w)
                        .opacity(lleno ? 1 : 0)
                }
                if enDirecto {
                    PilotoRadar(color: Diseno.rojoRelleno, activo: true, lado: 9)
                        .position(x: margen + 5, y: nivel)
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
        .allowsHitTesting(false)
        .onAppear {
            if menosMovimiento { lleno = true } else {
                withAnimation(.spring(duration: 0.8, bounce: 0.2).delay(0.1)) { lleno = true }
            }
        }
        .sensoryFeedback(.success, trigger: cubierto) { antes, ahora in ahora && !antes }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lo de este día")
        .accessibilityValue(objetivo > 0 ? "\(Formato.euros(euros)). \(aviso)" : Formato.euros(euros))
    }

    private func agua(nivel: CGFloat, fase: Double, arriba: CGFloat, base: CGFloat,
                      lienzo: CGFloat) -> some View {
        
        let ola: CGFloat = euros > 0.004 ? 1 : 0
        return ZStack {
            Ola(nivel: nivel - 5 * ola, alto: 7 * ola, vueltas: 1.1, fase: -fase * 0.5 + 1.2, cerrada: true)
                .fill(tinta.masa.opacity(tinta.fuerza.base * 0.7))
            Ola(nivel: nivel, alto: 3.5 * ola, vueltas: 1.4, fase: fase * 0.8, cerrada: true)
                .fill(tinta.relleno(arriba: arriba, base: base, lienzo: lienzo))
            Ola(nivel: nivel, alto: 3.5 * ola, vueltas: 1.4, fase: fase * 0.8, cerrada: false)
                .stroke(tinta.linea, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        }
    }

    private var aviso: String {
        if !cubierto { return "Faltan \(Formato.eurosJustos(falta))" }
        return porEncima > 0.5 ? "\(Formato.eurosJustos(porEncima)) por encima" : "Objetivo cubierto"
    }

    @ViewBuilder
    private func cota(nivel: CGFloat, meta: CGFloat, ancho: CGFloat) -> some View {
        let texto = Text(aviso)
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .contentTransition(.numericText(value: falta))
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        if cubierto {
            Label { texto } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Diseno.verdeRelleno)
            }
            .frame(width: max(0, ancho - 2 * margen), alignment: .trailing)
            .offset(x: margen, y: min(nivel, meta) - 34)
            .transition(.opacity)
        } else {
            let hueco = nivel - meta
            
            let cabe = hueco > 44
            HStack(spacing: 10) {
                texto.foregroundStyle(Marcador.apoyo)
                if cabe {
                    Cota().stroke(Marcador.apoyo, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                        .frame(width: 10, height: max(0, hueco - 18))
                }
            }
            .frame(width: max(0, ancho - 2 * margen), height: cabe ? hueco : 22, alignment: .trailing)
            .offset(x: margen, y: cabe ? meta : meta - 28)
            .transition(.opacity)
        }
    }
}

private struct Cota: Shape {
    func path(in r: CGRect) -> Path {
        var c = Path()
        c.move(to: CGPoint(x: r.midX, y: r.minY)); c.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        c.move(to: CGPoint(x: r.minX, y: r.minY)); c.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        c.move(to: CGPoint(x: r.minX, y: r.maxY)); c.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        return c
    }
}

private struct Ola: Shape {
    var nivel: CGFloat
    var alto: CGFloat
    let vueltas: Double
    let fase: Double
    let cerrada: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(nivel, alto) }
        set { nivel = newValue.first; alto = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var c = Path()
        let pasos = 48
        for i in 0...pasos {
            let t = Double(i) / Double(pasos)
            let p = CGPoint(x: r.width * CGFloat(t),
                            y: nivel + alto * CGFloat(sin(t * vueltas * 2 * .pi + fase)))
            if i == 0 { c.move(to: p) } else { c.addLine(to: p) }
        }
        if cerrada {
            c.addLine(to: CGPoint(x: r.width, y: r.maxY))
            c.addLine(to: CGPoint(x: 0, y: r.maxY))
            c.closeSubpath()
        }
        return c
    }
}
