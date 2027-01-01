import SwiftUI

struct AnilloDia: View {
    let dia: PantallaHucha.DiaHucha
    
    var objetivoPorDefecto: Double = 0
    var grosor: CGFloat = 12

    var animado = true
    
    var espera: Double = 0.15

    @Environment(\.accessibilityReduceMotion) private var menosMovimiento

    @Environment(\.accessibilityDifferentiateWithoutColor) private var sinColor
    @State private var avance: Double = 0

    private var objetivo: Double { dia.objetivo ?? objetivoPorDefecto }

    private var partes: PartesDelAnillo {
        let o = max(objetivo, 0.0001)
        let falta = dia.falta ?? max(0, objetivo - dia.ganado)
        let propio = objetivo > 0 ? min(1, max(0, (objetivo - falta) / o)) : 0
        let reserva = dia.cerrado ? min(1 - propio, max(0, dia.relleno / o)) : 0
        let nadie = dia.cerrado ? min(1 - propio - reserva, max(0, (falta - dia.relleno) / o)) : 0
        return PartesDelAnillo(propio: propio, reserva: reserva, nadie: nadie,
                               extra: min(3, max(0, dia.aporte / o)))
    }

    var body: some View {
        let p = partes
        let k = animado ? avance : 1
        let trazo = StrokeStyle(lineWidth: grosor, lineCap: .round)
        ZStack {
            Circle().stroke(Diseno.verdeRelleno.opacity(0.2), lineWidth: grosor)
            tramo(.propio, p, k).stroke(Diseno.verdeRelleno, style: trazo)
            tramo(.reserva, p, k).stroke(Diseno.azulRelleno, style: trazo)
            tramo(.nadie, p, k).stroke(Diseno.rojoRelleno,
                                       style: sinColor ? AnilloDia.aRayas(grosor) : trazo)

            ForEach(0..<Int(p.extra.rounded(.up)), id: \.self) { vuelta in
                if grosor >= 8 {
                    tramo(.punta(vuelta), p, k)
                        .stroke(Diseno.verdeRelleno, style: trazo)
                        .shadow(color: .black.opacity(0.4), radius: grosor * 0.2, x: 0,
                                y: grosor * 0.15)
                }
                tramo(.vuelta(vuelta), p, k).stroke(Diseno.verdeRelleno, style: trazo)
            }
        }
        .rotationEffect(.degrees(-90))
        .padding(grosor / 2)
        .onAppear {
            guard animado else { return }
            if menosMovimiento { avance = 1; return }

            let duracion = (grosor < 6 ? 0.6 : 1.0) + 0.25 * p.extra
            withAnimation(.smooth(duration: duracion).delay(espera)) { avance = 1 }
        }
        .animation(menosMovimiento || !animado ? nil : .smooth(duration: 0.6), value: dia)
    }

    static func aRayas(_ grosor: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: grosor, lineCap: .butt, dash: [grosor * 0.7, grosor * 0.55])
    }

    private func tramo(_ cual: TramoDelAnillo.Cual, _ p: PartesDelAnillo,
                       _ k: Double) -> TramoDelAnillo {
        TramoDelAnillo(cual: cual, avance: k, propio: p.propio, reserva: p.reserva,
                       nadie: p.nadie, extra: p.extra)
    }
}

private struct PartesDelAnillo {
    let propio: Double
    let reserva: Double
    let nadie: Double
    let extra: Double
}

private struct TramoDelAnillo: Shape {
    enum Cual { case propio, reserva, nadie, vuelta(Int), punta(Int) }
    let cual: Cual
    
    var avance: Double
    var propio: Double
    var reserva: Double
    var nadie: Double
    var extra: Double

    var animatableData: AnimatablePair<Double, AnimatablePair<AnimatablePair<Double, Double>,
                                                             AnimatablePair<Double, Double>>> {
        get {
            AnimatablePair(avance, AnimatablePair(AnimatablePair(propio, reserva),
                                                  AnimatablePair(nadie, extra)))
        }
        set {
            avance = newValue.first
            propio = newValue.second.first.first
            reserva = newValue.second.first.second
            nadie = newValue.second.second.first
            extra = newValue.second.second.second
        }
    }

    func path(in r: CGRect) -> Path {
        let delDia = propio + reserva + nadie
        
        let punta = (delDia + extra) * avance
        switch cual {
        case .propio: return arco(0, min(punta, propio), en: r)
        case .reserva: return arco(propio, min(punta, propio + reserva), en: r)
        case .nadie: return arco(propio + reserva, min(punta, delDia), en: r)
        case .vuelta(let n): return arco(0, min(1, punta - delDia - Double(n)), en: r)
        case .punta(let n):
            let fin = min(1, punta - delDia - Double(n))
            return fin > 0.02 ? arco(fin - 0.012, fin, en: r) : Path()
        }
    }

    private func arco(_ desde: Double, _ hasta: Double, en r: CGRect) -> Path {
        guard hasta - desde > 0.002 else { return Path() }
        return Circle().trim(from: desde, to: hasta).path(in: r)
    }
}

struct TiraDelMes: View {
    
    let mes: String
    let dias: [String: PantallaHucha.DiaHucha]
    
    let hoy: String?

    private var cuantos: Int {
        let p = mes.split(separator: "-")
        guard p.count == 2, let a = Int(p[0]), let m = Int(p[1]),
              let fecha = DateComponents(calendar: .current, year: a, month: m, day: 1).date
        else { return 30 }
        return Calendar.current.range(of: .day, in: .month, for: fecha)?.count ?? 30
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...max(1, cuantos), id: \.self) { d in
                segmento("\(mes)-" + String(format: "%02d", d))
            }
        }
        .frame(height: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Días del mes")
        .accessibilityValue(resumen)
    }

    @ViewBuilder
    private func segmento(_ clave: String) -> some View {
        if clave == hoy {
            Capsule()
                .strokeBorder(Color.primary.opacity(0.7), lineWidth: 1.5)
        } else if let d = dias[clave], d.cerrado {
            Capsule().fill(PantallaHucha.DiaHucha.color(d))
        } else {
            Capsule().fill(Marcador.apoyo.opacity(0.22))
        }
    }

    private var resumen: String {
        let cerrados = dias.values.filter { $0.cerrado && $0.fecha.hasPrefix(mes) }
        let rojos = cerrados.filter(\.falto).count
        let azules = cerrados.filter { !$0.falto && $0.relleno > 0.004 }.count
        return "\(cerrados.count - rojos - azules) llegaste, \(azules) los puso la reserva, "
            + "\(rojos) sin cubrir"
    }
}

extension PantallaHucha.DiaHucha {
    
    static func color(_ d: PantallaHucha.DiaHucha) -> Color {
        if d.falto { return Diseno.rojoRelleno }
        if d.relleno > 0.004 { return Diseno.azulRelleno }
        return Diseno.verdeRelleno
    }

    func sinDirecto(objetivo o: Double) -> Bool {
        guard let falta, o > 0 else { return false }
        return ganado > 0.004 && falta >= o - 0.005
    }
}

extension Formato {

    static func eurosRedondos(_ valor: Double) -> String {
        if Privacidad.compartida.oculta { return "••• €" }      
        return Formato.conMenos(valor.formatted(.currency(code: "EUR").precision(.fractionLength(0))
            .locale(Locale(identifier: "es_ES"))))
    }

    static func eurosJustos(_ valor: Double) -> String {
        abs(valor - valor.rounded()) < 0.005 ? eurosRedondos(valor) : euros(valor)
    }

    static func diaSemana(_ iso: String) -> String {
        let p = iso.split(separator: "-")
        guard p.count == 3, let a = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]),
              let fecha = DateComponents(calendar: .current, year: a, month: m, day: d).date
        else { return iso }
        let dias = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"]
        return "\(dias[Calendar.current.component(.weekday, from: fecha) - 1]) \(d)"
    }
}
