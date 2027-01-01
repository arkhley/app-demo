import SwiftUI

struct SerieCobrado: Equatable {
    struct Punto: Equatable {
        let fecha: String
        let euros: Double
    }
    let paso: String
    let puntos: [Punto]

    init?(_ json: Any?) {
        guard let j = json as? [String: Any],
              let lista = j["puntos"] as? [[String: Any]], lista.count >= 2 else { return nil }
        paso = j["paso"] as? String ?? "dia"
        puntos = lista.map {
            Punto(fecha: $0["f"] as? String ?? "",
                  euros: ($0["e"] as? Double) ?? Double($0["e"] as? Int ?? 0))
        }
    }

    func nombre(_ i: Int) -> String {
        guard puntos.indices.contains(i) else { return "" }
        let f = puntos[i].fecha
        switch paso {
        case "semana": return "Semana del \(Fechas.corta(f))"
        case "mes": return Self.nombreDelMes(Int(f.dropFirst(5).prefix(2)) ?? 0).capitalized
        default: return Self.dia(f)
        }
    }

    static func dia(_ iso: String) -> String { diaDeLaSemana(iso) + " " + Fechas.corta(iso) }

    static func nombreDelMes(_ mes: Int) -> String {
        let meses = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
                     "septiembre", "octubre", "noviembre", "diciembre"]
        return (1...12).contains(mes) ? meses[mes - 1] : ""
    }

    private static func diaDeLaSemana(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return "" }
        
        var (a, m) = (p[0], p[1])
        if m < 3 { m += 12; a -= 1 }
        let h = (p[2] + (13 * (m + 1)) / 5 + a % 100 + (a % 100) / 4 + (a / 100) / 4 + 5 * (a / 100)) % 7
        return ["Sáb", "Dom", "Lun", "Mar", "Mié", "Jue", "Vie"][h]
    }
}

struct MantenerYDeslizar: UIGestureRecognizerRepresentable {
    var espera: TimeInterval = 0.15
    var alEmpezar: (CGPoint) -> Void
    var alMover: (CGPoint) -> Void
    var alAcabar: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let r = UILongPressGestureRecognizer()
        r.minimumPressDuration = espera
        r.allowableMovement = 8
        return r
    }

    func updateUIGestureRecognizer(_ r: UILongPressGestureRecognizer, context: Context) {
        r.minimumPressDuration = espera
    }

    func handleUIGestureRecognizerAction(_ r: UILongPressGestureRecognizer, context: Context) {
        let p = context.converter.localLocation
        switch r.state {
        case .began: alEmpezar(p)
        case .changed: alMover(p)
        case .ended, .cancelled, .failed: alAcabar()
        default: break
        }
    }
}

struct EjeDeDias: Equatable {
    
    let casillas: Int
    
    let espacio: CGFloat
    
    let casillaDe: [Int]

    func centro(_ c: Int, en r: CGRect) -> CGFloat {
        let n = CGFloat(max(casillas, 1))
        let ancho = max(0, (r.width - espacio * (n - 1)) / n)
        return r.minX + CGFloat(c) * (ancho + espacio) + ancho / 2
    }
}

struct AroLatido: View {
    let color: Color
    @State private var abierto = false

    var body: some View {
        Circle()
            .stroke(color.opacity(abierto ? 0 : 0.55), lineWidth: 1.5)
            .frame(width: 22, height: 22)
            .scaleEffect(abierto ? 1.9 : 0.8)
            .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false), value: abierto)
            .onAppear { abierto = true }
            .allowsHitTesting(false)
    }
}

struct Curva: Shape {
    let puntos: [CGPoint]
    let base: CGFloat
    let cerrada: Bool

    func path(in rect: CGRect) -> Path {
        var c = Path()
        guard let primero = puntos.first else { return c }
        c.move(to: primero)

        let m = Self.pendientes(puntos)
        for i in 0..<(puntos.count - 1) {
            let a = puntos[i], b = puntos[i + 1]
            let dx = (b.x - a.x) / 3
            c.addCurve(to: b, control1: CGPoint(x: a.x + dx, y: a.y + dx * m[i]),
                       control2: CGPoint(x: b.x - dx, y: b.y - dx * m[i + 1]))
        }
        if cerrada, let ultimo = puntos.last {
            c.addLine(to: CGPoint(x: ultimo.x, y: base))
            c.addLine(to: CGPoint(x: primero.x, y: base))
            c.closeSubpath()
        }
        return c
    }

    static func pendientes(_ p: [CGPoint]) -> [CGFloat] {
        let n = p.count
        guard n > 1 else { return [CGFloat](repeating: 0, count: n) }
        var tramo = [CGFloat](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) {
            let h = p[i + 1].x - p[i].x
            tramo[i] = h > 0 ? (p[i + 1].y - p[i].y) / h : 0
        }
        func signo(_ v: CGFloat) -> CGFloat { v > 0 ? 1 : v < 0 ? -1 : 0 }
        var m = [CGFloat](repeating: 0, count: n)
        if n > 2 {
            for i in 1..<(n - 1) {
                let h0 = p[i].x - p[i - 1].x, h1 = p[i + 1].x - p[i].x
                guard h0 + h1 > 0 else { continue }
                let media = (tramo[i - 1] * h1 + tramo[i] * h0) / (h0 + h1)
                m[i] = (signo(tramo[i - 1]) + signo(tramo[i]))
                    * min(abs(tramo[i - 1]), abs(tramo[i]), 0.5 * abs(media))
            }
            m[0] = (3 * tramo[0] - m[1]) / 2
            m[n - 1] = (3 * tramo[n - 2] - m[n - 2]) / 2
        } else {
            m[0] = tramo[0]
            m[1] = tramo[0]
        }
        return m
    }
}

struct PilotoRadar: View {
    let color: Color
    let activo: Bool
    var lado: CGFloat = 8

    @Environment(\.accessibilityReduceMotion) private var menosMovimiento
    @State private var abierto = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: lado, height: lado)
            .background {
                if activo && !menosMovimiento {
                    Circle()
                        .fill(color.opacity(abierto ? 0 : 0.5))
                        .scaleEffect(abierto ? 2.8 : 1)
                        .animation(.easeOut(duration: 1.4).repeatForever(autoreverses: false),
                                   value: abierto)
                }
            }
            .shadow(color: activo ? color.opacity(0.6) : .clear, radius: 3, x: 0, y: 1)
            .onAppear { abierto = true }
            .accessibilityHidden(true)
    }
}

struct Aparicion: ViewModifier {
    let orden: Int
    @Environment(\.accessibilityReduceMotion) private var menosMovimiento
    @State private var vista = false

    func body(content: Content) -> some View {
        content
            .opacity(vista ? 1 : 0)
            .offset(y: vista ? 0 : 12)
            .onAppear {
                if menosMovimiento { vista = true; return }
                withAnimation(.smooth(duration: 0.45).delay(0.05 + Double(orden) * 0.07)) {
                    vista = true
                }
            }
    }
}

extension View {
    func aparicion(_ orden: Int) -> some View { modifier(Aparicion(orden: orden)) }
}
