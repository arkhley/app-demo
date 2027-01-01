import SwiftUI

struct PerlasDeNoches: View {
    let guardadas: Int
    
    let parte: Double

    @Environment(\.accessibilityReduceMotion) private var menosMovimiento
    @State private var llegadas = false

    private static let sitios = 7
    private var deMas: Int { guardadas > Self.sitios ? guardadas - (Self.sitios - 1) : 0 }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<Self.sitios, id: \.self) { i in
                if i > 0 { Spacer(minLength: 4) }
                sitio(i)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 48)
                    .scaleEffect(llegadas ? 1 : 0.6)
                    .opacity(llegadas ? 1 : 0)
                    .animation(menosMovimiento ? nil
                               : .spring(duration: 0.45, bounce: 0.3).delay(0.06 * Double(i)),
                               value: llegadas)
            }
        }
        .onAppear { llegadas = true }
        .sensoryFeedback(.success, trigger: guardadas) { antes, ahora in ahora > antes }
        
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func sitio(_ i: Int) -> some View {
        if deMas > 0, i == Self.sitios - 1 {
            Text("+\(deMas)")
                .font(.system(.body, design: .rounded).weight(.bold))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .foregroundStyle(Diseno.azulEnCampo)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Diseno.azulRelleno.opacity(0.16), in: .circle)
        } else {
            Perla(llena: i < guardadas, parte: i == guardadas ? parte : 0)
        }
    }
}

private struct Perla: View {
    let llena: Bool
    let parte: Double

    @Environment(\.accessibilityReduceMotion) private var menosMovimiento
    @State private var nivel: Double = 0

    var body: some View {
        ZStack {
            if llena {
                Circle()
                    .fill(LinearGradient(colors: [Color(red: 0.33, green: 0.68, blue: 1),
                                                  Color(red: 0.03, green: 0.44, blue: 0.93)],
                                         startPoint: .top, endPoint: .bottom))
                    .shadow(color: Diseno.azulRelleno.opacity(0.28), radius: 5, y: 3)
                Image(systemName: "moon.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(-18))
                    .padding(12.5)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            } else if parte > 0.02 {
                Circle().fill(Color.primary.opacity(0.07))
                AguaDePerla(nivel: nivel)
                    .fill(Diseno.azulRelleno)
                    .clipShape(.circle)
                    .padding(1.5)
                Circle().strokeBorder(Diseno.azulRelleno.opacity(0.55), lineWidth: 1.5)
            } else {
                Circle().strokeBorder(Marcador.apoyo.opacity(0.7),
                                      style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            }
        }
        .animation(menosMovimiento ? nil : .spring(duration: 0.5, bounce: 0.35), value: llena)
        .onAppear {
            withAnimation(menosMovimiento ? nil : .spring(duration: 0.8, bounce: 0.2).delay(0.45)) {
                nivel = parte
            }
        }
        .onChange(of: parte) { _, x in
            withAnimation(menosMovimiento ? nil : .smooth) { nivel = x }
        }
    }
}

private struct AguaDePerla: Shape {
    var nivel: Double

    var animatableData: Double {
        get { nivel }
        set { nivel = newValue }
    }

    func path(in r: CGRect) -> Path {
        guard nivel > 0.001 else { return Path() }
        
        let y0 = r.maxY - r.height * min(0.92, max(0.08, nivel))
        let alto = r.height * 0.045
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        for i in 0...24 {
            let t = Double(i) / 24
            p.addLine(to: CGPoint(x: r.minX + r.width * t, y: y0 + alto * sin(t * 2 * .pi + 2.4)))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

struct BarraDelRitmo: View {
    let ganado: Double
    let tocaba: Double
    let objetivo: Double

    @Environment(\.accessibilityReduceMotion) private var menosMovimiento
    @State private var crecida = false

    private var tope: Double { max(objetivo, ganado, tocaba, 0.01) }

    var body: some View {
        VStack(alignment: .leading, spacing: Diseno.hueco2) {
            GeometryReader { g in
                let ancho = g.size.width
                let xGanado = ancho * max(0, ganado) / tope
                let xTocaba = ancho * max(0, tocaba) / tope
                ZStack(alignment: .leading) {
                    Rectangle().fill(Marcador.apoyo.opacity(0.18))
                    if tocaba > ganado {
                        Rectangle().fill(Diseno.rojoRelleno.opacity(0.75))
                            .frame(width: crecida ? xTocaba : 0)
                    }
                    Rectangle().fill(Diseno.verdeRelleno)
                        .frame(width: crecida ? xGanado : 0)
                }
                .clipShape(.capsule)
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.primary)
                        .frame(width: 3, height: 24)
                        .padding(1.5)
                        .background(Diseno.superficie.opacity(0.7), in: .capsule)
                        .offset(x: min(max(xTocaba - 3, 0), ancho - 6))
                        .opacity(crecida ? 1 : 0)
                }
                .animation(menosMovimiento ? nil : .spring(duration: 0.8, bounce: 0.2).delay(0.1),
                           value: crecida)
                .animation(menosMovimiento ? nil : .smooth, value: ganado)
            }
            .frame(height: 12)
            .padding(.vertical, 7)
            .onAppear { crecida = true }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    leyendaGanado
                    Spacer(minLength: Diseno.hueco2)
                    leyendaTocaba
                }
                VStack(alignment: .leading, spacing: 2) { leyendaGanado; leyendaTocaba }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ganado \(Formato.eurosRedondos(ganado)); tocaba "
                            + "\(Formato.eurosRedondos(tocaba)) de \(Formato.eurosRedondos(objetivo))")
    }

    private var leyendaGanado: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("Ganado").foregroundStyle(.apoyo)
            cifra(ganado)
        }
        .font(.subheadline)
    }

    private var leyendaTocaba: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("Tocaba").foregroundStyle(.apoyo)
            cifra(tocaba)
            Text("de \(Formato.eurosRedondos(objetivo))").foregroundStyle(.apoyo).monospacedDigit()
        }
        .font(.subheadline)
    }

    private func cifra(_ x: Double) -> some View {
        Text(Formato.eurosRedondos(x))
            .font(.system(.callout, design: .rounded).weight(.bold))
            .monospacedDigit()
            .contentTransition(.numericText(value: x))
    }
}

struct FilaDelDia: View {
    let dia: PantallaHucha.DiaHucha
    let titulo: String
    var objetivoPorDefecto: Double = 0
    
    var ahorra: Double = 0
    var espera: Double = 0.15

    private var objetivo: Double { dia.objetivo ?? objetivoPorDefecto }

    var body: some View {
        HStack(spacing: Diseno.hueco2) {
            AnilloDia(dia: dia, objetivoPorDefecto: objetivoPorDefecto, grosor: 7, espera: espera)
                .frame(width: 44, height: 44)
                .id(dia.fecha)
                .transition(.identity)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Diseno.hueco2) {
                    izquierda.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: Diseno.hueco1)
                    VStack(alignment: .trailing, spacing: 2) { lineas }
                }
                VStack(alignment: .leading, spacing: 2) { izquierda; lineas }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minHeight: 64)
        .accessibilityElement(children: .combine)
    }

    private var izquierda: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(titulo).font(.body.weight(.semibold))
                if !dia.cerrado {
                    Text("hasta las 09:00").font(.footnote).foregroundStyle(.apoyo)
                }
            }
            Text("\(Formato.euros(dia.ganado)) de \(Formato.eurosJustos(objetivo))")
                .font(.footnote).foregroundStyle(.apoyo)
                .monospacedDigit()
                .contentTransition(.numericText(value: dia.ganado))
        }
    }

    @ViewBuilder
    private var lineas: some View {
        ForEach(Array(efectos.enumerated()), id: \.offset) { _, e in
            Text(e.texto)
                .font(e.menor ? .footnote : .subheadline.weight(.semibold))
                .foregroundStyle(e.color)
                .monospacedDigit()
        }
    }

    private struct Efecto {
        let texto: String
        let color: AnyShapeStyle
        var menor = false
    }

    private var efectos: [Efecto] {
        var r: [Efecto] = []
        let falta = dia.falta ?? max(0, objetivo - dia.ganado)
        if dia.aporte > 0.004 {
            r.append(Efecto(texto: "+\(Formato.euros(dia.aporte)) a la Reserva",
                            color: AnyShapeStyle(Diseno.verdeEnCampo)))
        }
        if dia.cerrado {
            if dia.falto {
                r.append(Efecto(texto: "sin cubrir \(Formato.euros(max(0, falta - dia.relleno)))",
                                color: AnyShapeStyle(Diseno.rojoEnCampo)))
            }
            if dia.relleno > 0.004 {
                r.append(Efecto(texto: "la Reserva puso \(Formato.euros(dia.relleno))",
                                color: AnyShapeStyle(Diseno.azulEnCampo), menor: !r.isEmpty))
            }
        } else if dia.aporte <= 0.004, falta > 0.004 {
            r.append(Efecto(texto: "faltan \(Formato.euros(falta))",
                            color: AnyShapeStyle(Diseno.naranjaEnCampo)))
        }

        if dia.sinDirecto(objetivo: objetivo) {
            r.append(Efecto(texto: "sin directo", color: AnyShapeStyle(.apoyo), menor: true))
        }
        if ahorra > 0.004 {
            r.append(Efecto(texto: "ahorra \(Formato.euros(ahorra))", color: AnyShapeStyle(.apoyo),
                            menor: true))
        }
        return r
    }
}

struct FilaPorApartar: View {
    let cobro: CobrosHucha.Cobro
    
    let mesActual: String
    let trabajando: Bool
    let marcar: () -> Void

    @State private var abierta = false

    private var hecho: Bool { cobro.apartado && cobro.faltaMas <= 0.004 }
    private var euros: Double {
        cobro.apartado && cobro.faltaMas > 0.004 ? cobro.faltaMas : (cobro.paraLaHucha ?? 0)
    }
    private var nombre: String { Diseno.nombreDePlataforma(cobro.plataforma) }

    private var llego: String {
        cobro.fecha.hasPrefix(mesActual)
            ? "el \(Fechas.diaDeLaSemana(cobro.fecha)) \(Int(cobro.fecha.suffix(2)) ?? 0)"
            : "el \(Formato.diaCorto(cobro.fecha))"
    }

    private var detalle: String {
        if cobro.apartado, cobro.faltaMas > 0.004 { return "Faltan \(Formato.euros(cobro.faltaMas)) más" }
        if !cobro.mes.isEmpty, cobro.mes != mesActual {
            return "Llegó \(llego) · Reserva de \(CobrosHucha.nombreDelMes(cobro.mes))"
        }
        return "Llegó \(llego) · \(Formato.euros(cobro.euros))"
    }

    private var mas: [String] {
        var r = [cobro.etiqueta]
        if cobro.apartado || cobro.mes != mesActual {
            r.append("Llegó \(llego) · \(Formato.euros(cobro.euros))")
        }
        if cobro.otrosMeses {
            r.append("\(Formato.euros(cobro.eurosDelMes)) son de \(CobrosHucha.nombreDelMes(cobro.mes))")
        }
        if cobro.paraImpuestos > 0.004 { r.append("\(Formato.euros(cobro.paraImpuestos)) para impuestos") }
        return r.filter { !$0.isEmpty }
    }

    var body: some View {
        HStack(alignment: .center, spacing: Diseno.hueco2) {
            Button {
                withAnimation(Diseno.suave) { abierta.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: Diseno.hueco2) {
                    Circle().fill(Diseno.colorDePlataforma(cobro.plataforma))
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline) { titulo; Spacer(minLength: 6); importe }
                            VStack(alignment: .leading, spacing: 2) { titulo; importe }
                        }
                        Text(detalle).font(.footnote).foregroundStyle(.apoyo).monospacedDigit()
                        if abierta {
                            ForEach(mas, id: \.self) {
                                Text($0).font(.footnote).foregroundStyle(.apoyo).monospacedDigit()
                            }
                            .transition(.opacity)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(abierta ? "Oculta el detalle" : "Enseña el detalle")

            Button(action: marcar) {
                ZStack {
                    Circle().fill(hecho ? Diseno.verdeRelleno : Diseno.azulRelleno)
                    if trabajando {
                        ProgressView().controlSize(.small).tint(.white)
                    } else {
                        Image(systemName: "checkmark").font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 32, height: 32)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
            }
            .buttonStyle(Hundirse())
            .disabled(trabajando)
            .animation(Diseno.suave, value: hecho)
            .sensoryFeedback(.success, trigger: hecho) { _, ahora in ahora }
            .accessibilityLabel(hecho ? "Apartado. Toca para desmarcar"
                                : "Apartar \(Formato.euros(euros)) del cobro de \(nombre), llegó \(llego)")
        }
    }

    private var titulo: some View { Text(nombre).font(.body.weight(.semibold)) }

    private var importe: some View {
        Text(Formato.euros(euros))
            .font(.system(.title3, design: .rounded).weight(.bold))
            .foregroundStyle(hecho ? Diseno.verdeEnCampo : Diseno.azulEnCampo)
            .monospacedDigit()
            .fixedSize()
    }
}
