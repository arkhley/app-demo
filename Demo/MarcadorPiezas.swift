import SwiftUI

enum Marcador {

    static func paleta(_ clave: String) -> [Color] {
        switch clave {
        case "plataforma1": return [.orange, ambar, .pink]
        case "plataforma2": return [.purple, .pink, .indigo]
        case "tienda": return [.blue, .cyan, .indigo]
        case "todo": return [.green, .mint, .teal]
        default: return [.blue, .cyan, .mint]
        }
    }

    static let ambar = Color(UIColor { rasgos in
        rasgos.userInterfaceStyle == .dark ? UIColor(red: 1.0, green: 0.62, blue: 0.14, alpha: 1)
                                           : .systemYellow
    })

    static let apoyo = Diseno.sobreTinte
}

struct CampoDeColor: View {
    let plataforma: String
    
    var enDirecto = false

    @Environment(\.colorScheme) private var modo
    @Environment(\.accessibilityReduceMotion) private var menosMovimiento
    @Environment(\.accessibilityReduceTransparency) private var menosTransparencia
    @Environment(\.tema) private var tema

    var body: some View {
        ZStack {
            if tema.esDeFoto {
                FondoDeFoto()
                if enDirecto { luzDelDirecto }
            } else if tema.esOriginal {
                malla.id(tema.id)
            } else {
                
                FondoDeTema(sitio: .inicio(plataforma: plataforma, directo: enDirecto))
                    .id(tema.id)
            }
        }
        .ignoresSafeArea()
    }

    nonisolated static func tonos(_ plataforma: String, tema: Tema, oscuro: Bool) -> [Color] {
        if let delTema = tema.tonosDelCampo(plataforma) { return delTema }
        return Marcador.paleta(plataforma).map { $0.mix(with: mezcla(oscuro), by: fuerza(oscuro)) }
    }

    private nonisolated static func mezcla(_ oscuro: Bool) -> Color { oscuro ? .black : .white }
    private nonisolated static func fuerza(_ oscuro: Bool) -> Double { oscuro ? 0.32 : 0.22 }

    private var malla: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: menosMovimiento)) { t in
            degradado(Float(menosMovimiento ? 0 : t.date.timeIntervalSinceReferenceDate))
        }

        .opacity(menosTransparencia ? 0.6 : 1)
    }

    private func degradado(_ s: Float) -> MeshGradient {
        let latido: Float = enDirecto && !menosMovimiento ? 0.08 * sin(s * 2.4) : 0
        let oscuro = modo == .dark
        var a = Self.tonos(plataforma, tema: tema, oscuro: oscuro)

        if enDirecto {
            a[1] = a[1].mix(with: Color.red.mix(with: Self.mezcla(oscuro), by: Self.fuerza(oscuro)), by: 0.7)
        }
        let base = tema.colorDeFondo
        let medio = a.map { $0.mix(with: base, by: 0.55) }
        return MeshGradient(
            width: 3, height: 4,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.24 + 0.03 * sin(s * 0.5)],
                [0.5 + 0.10 * sin(s * 0.33), 0.28 + 0.05 * cos(s * 0.41) + latido],
                [1, 0.22 + 0.03 * cos(s * 0.47)],
                [0, 0.50], [0.5 + 0.06 * cos(s * 0.29), 0.54], [1, 0.48],
                [0, 1], [0.5, 1], [1, 1],
            ],
            colors: [
                a[0], a[1], a[2],
                a[2], a[0], a[1],
                medio[1], medio[2], medio[0],
                base, base, base,
            ])
    }

    private var luzDelDirecto: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: menosMovimiento)) { t in
            let s = menosMovimiento ? 0 : t.date.timeIntervalSinceReferenceDate
            let latido = menosMovimiento ? 1 : 0.75 + 0.25 * sin(s * 2.4)
            GeometryReader { g in
                RadialGradient(colors: [Joya.luzDirecto.opacity((modo == .dark ? 0.34 : 0.3) * latido),
                                        Joya.luzDirecto.opacity(0)],
                               center: UnitPoint(x: 0.5, y: 0.12),
                               startRadius: 0, endRadius: max(g.size.width, 1) * 0.8)
                    .blendMode(modo == .dark ? .plusLighter : .normal)
            }
        }
        .accessibilityHidden(true)
    }
}

struct EquiposDeCristal: View {
    let equipos: [(clave: String, nombre: String)]
    let elegido: String
    let elegir: (String) -> Void
    @Namespace private var espacio
    @Environment(\.accessibilityReduceTransparency) private var menosTransparencia
    @Environment(\.colorScheme) private var modo

    var body: some View {
        ScrollViewReader { lector in
            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(equipos, id: \.clave) { e in
                            let esta = e.clave == elegido
                            let color = Diseno.colorDePlataforma(e.clave)
                            Button { elegir(e.clave) } label: {
                                HStack(spacing: 7) {
                                    Circle().fill(color.gradient).frame(width: 9, height: 9)
                                    Text(e.nombre)
                                        .font(.subheadline.weight(esta ? .semibold : .medium))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)

                                .foregroundStyle(esta || (modo == .dark)
                                                 ? AnyShapeStyle(.primary) : AnyShapeStyle(Marcador.apoyo))
                                .cristal(.regular.tint(esta ? color.opacity(0.35) : .clear).interactive(),
                                         en: .capsule)
                                
                                .overlay {
                                    if esta && menosTransparencia {
                                        Capsule().strokeBorder(color, lineWidth: 1.5)
                                    }
                                }
                                .glassEffectID(e.clave, in: espacio)
                                .contentShape(.capsule)
                            }
                            .buttonStyle(.plain)
                            .id(e.clave)
                            .accessibilityLabel(e.nombre)
                            .accessibilityAddTraits(esta ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, Diseno.margen)
                    .padding(.vertical, 2)
                }
            }
            .scrollClipDisabled()
            .modifier(BordeQueSigue())
            .onChange(of: elegido) { _, nuevo in
                withAnimation(Diseno.suave) { lector.scrollTo(nuevo, anchor: .center) }
            }
        }

        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

struct PastillaDeCristal: View {
    let texto: String
    var icono: String?
    var tinte: Color = .clear
    
    var piloto: Color?

    var hueco = false

    @Environment(\.colorScheme) private var modo

    private var fuerzaTinte: Double { modo == .dark ? 0.16 : 0.28 }

    var body: some View {
        let contenido = HStack(spacing: 6) {
            if let piloto {
                PilotoRadar(color: piloto, activo: true, lado: 7)
            } else if let icono {
                Image(systemName: icono).imageScale(.small)
            }
            Text(texto).lineLimit(1)
        }
        .font(.footnote.weight(.semibold))
        .monospacedDigit()
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        Group {
            if hueco {
                contenido.hidden().accessibilityHidden(true)
            } else {
                contenido.cristal(.regular.tint(tinte.opacity(fuerzaTinte)), en: .capsule)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

struct CifraMarcador: View {
    let euros: Double
    
    var grande = false
    @ScaledMetric(relativeTo: .largeTitle) private var normal: CGFloat = 80
    @ScaledMetric(relativeTo: .largeTitle) private var enorme: CGFloat = 110

    private var tam: CGFloat { grande ? min(enorme, 124) : min(normal, 104) }

    var body: some View {
        Text(Formato.eurosRedondos(euros))
            .font(.system(size: tam, weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText(value: euros))
            .lineLimit(1)
            .minimumScaleFactor(0.45)
            
            .chocableComoTexto(tamano: tam)
            .accessibilityLabel(Formato.euros(euros))
    }
}

struct CintaDeDias: View {
    
    let valores: [Double?]
    
    let hoy: Int?
    let color: Color
    var enDirecto = false
    
    var hoyCubierto = false
    
    var resaltada: Int?
    
    var version: String = ""

    @Environment(\.colorScheme) private var modo
    @Environment(\.accessibilityReduceMotion) private var menosMovimiento
    @State private var subida = false

    private static let alto: CGFloat = 30

    static func espacio(_ casillas: Int) -> CGFloat { casillas > 20 ? 3 : 5 }

    var body: some View {
        let tinta: Color = modo == .dark ? .white : color
        HStack(alignment: .bottom, spacing: Self.espacio(valores.count)) {
            ForEach(valores.indices, id: \.self) { i in
                raya(i, valor: valores[i], tinta: tinta)
                    .chocable(.capsula, reacciona: true)
                    .scaleEffect(x: 1, y: subida || menosMovimiento ? 1 : 0.1, anchor: .bottom)
                    .animation(menosMovimiento ? nil
                               : .spring(duration: 0.55, bounce: 0.35).delay(Double(i) * 0.014),
                               value: subida)
            }
        }
        .frame(height: Self.alto, alignment: .bottom)
        .onAppear { subida = true }
        .onChange(of: version) {
            guard !menosMovimiento else { return }
            subida = false
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(30))
                subida = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(resumen)
    }

    @ViewBuilder
    private func raya(_ i: Int, valor: Double?, tinta: Color) -> some View {
        let esHoy = i == hoy
        let luz = resaltada == i
        let atenuada = resaltada != nil && !luz
        if esHoy && hoyCubierto {
            
            Capsule()
                .fill(Diseno.azulRelleno.gradient)
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: 7, weight: .heavy))
                        .foregroundStyle(.white)
                }
                .frame(height: Self.alto)
                .shadow(color: Diseno.azulRelleno.opacity(0.6), radius: 4, x: 0, y: 1)
                .transition(.scale.combined(with: .opacity))
        } else if esHoy {
            Capsule()
                .fill(enDirecto ? AnyShapeStyle(Diseno.rojoRelleno.gradient) : AnyShapeStyle(tinta.gradient))
                .overlay { filo }
                .frame(height: (valor ?? 0) > 0 || enDirecto ? Self.alto : 14)
                .shadow(color: (enDirecto ? Diseno.rojoRelleno : color).opacity(0.6), radius: 4, x: 0, y: 1)
                .modifier(LatidoDeHoy(activo: !menosMovimiento))
                .opacity(atenuada ? 0.45 : 1)
        } else if let v = valor {
            if v > 0 {
                Capsule()
                    .fill(tinta.gradient)
                    .overlay { filo }
                    .frame(height: Self.alto)
                    .shadow(color: color.opacity(luz ? 0.9 : 0.35), radius: luz ? 7 : 2, x: 0, y: 1)
                    .opacity(atenuada ? 0.45 : 1)
            } else {
                
                Capsule().fill(.secondary.opacity(0.35)).frame(height: 6)
                    .opacity(atenuada ? 0.5 : 1)
            }
        } else {
            Capsule().strokeBorder(Marcador.apoyo.opacity(0.5), lineWidth: 1).frame(height: 10)
        }
    }

    @ViewBuilder
    private var filo: some View {
        if modo == .light {
            Capsule().strokeBorder(.black.opacity(0.45), lineWidth: 0.75)
        }
    }

    private var resumen: String {
        let pasados = valores.compactMap { $0 }
        let emitidos = pasados.filter { $0 > 0 }.count
        let quedan = valores.filter { $0 == nil }.count
        var partes = ["\(emitidos) de \(pasados.count) días con ingresos"]
        if quedan > 0 { partes.append(quedan == 1 ? "queda 1 día" : "quedan \(quedan) días") }
        if enDirecto { partes.append("hoy en directo") }
        if hoyCubierto { partes.append("objetivo de hoy cubierto") }
        return partes.joined(separator: ", ")
    }
}

private struct LatidoDeHoy: ViewModifier {
    let activo: Bool
    @State private var arriba = false

    func body(content: Content) -> some View {
        content
            .opacity(activo && arriba ? 0.6 : 1)
            .animation(activo ? .easeInOut(duration: 1.1).repeatForever(autoreverses: true) : nil,
                       value: arriba)
            .onAppear { if activo { arriba = true } }
    }
}

struct ResaltarFila: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color(.systemGray4) : .clear)
            .animation(configuration.isPressed ? nil : .easeOut(duration: 0.3),
                       value: configuration.isPressed)
    }
}

struct Hundirse: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var menosMovimiento

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !menosMovimiento ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.3), value: configuration.isPressed)
    }
}

struct TituloDeSeccion: View {
    let texto: String
    var dato: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(texto).font(.title3.weight(.bold))
            Spacer()
            if let dato {
                Text(dato).font(.subheadline.weight(.medium)).monospacedDigit()
                    .foregroundStyle(Marcador.apoyo)
            }
        }
        .padding(.top, Diseno.hueco3)
        .accessibilityAddTraits(.isHeader)
    }
}

struct BordeDeArribaSuave: ViewModifier {
    let activo: Bool

    func body(content: Content) -> some View {
        if activo {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

struct BordeQueSigue: ViewModifier {
    @State private var quedaMas = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { g in
                g.visibleRect.maxX < g.contentSize.width - 2
            } action: { _, nuevo in
                withAnimation(.easeOut(duration: 0.2)) { quedaMas = nuevo }
            }
            .mask {
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(quedaMas ? 0 : 1)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 36)
                }
                
                .padding(.vertical, -8)
            }
    }
}
