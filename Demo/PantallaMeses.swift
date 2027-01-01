import SwiftUI

struct PantallaMeses: View {
    
    var mes = ""
    @State var plataforma = "todo"

    @Environment(Sesion.self) private var sesion

    typealias Mes = PantallaHistorial.Mes

    @State private var meses: [Mes] = []          
    @State private var estado: Carga<Bool> = .cargando
    @State private var medida: HistorialNuevo.Medida = .total
    @State private var elegido: String?
    @State private var fichas: [String: FichaDeCobros] = [:]
    @State private var plataformas: [(clave: String, nombre: String)] = []

    private var elMes: Mes? { meses.first { $0.clave == elegido } ?? meses.last }
    private var indice: Int { meses.firstIndex { $0.clave == elMes?.clave } ?? 0 }
    private var tinte: Color { Diseno.colorDePlataforma(plataforma) }
    private var ficha: FichaDeCobros? { elMes.flatMap { fichas[$0.clave] } }

    var body: some View {
        ScrollViewReader { lector in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch estado {
                    case .cargando:
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                    case .error(let qué):
                        Vacio(icono: "wifi.exclamationmark", titulo: "No se ha podido cargar", detalle: qué)
                            .frame(maxWidth: .infinity).padding(.top, Diseno.hueco5)
                    case .vacio:
                        Vacio(icono: "calendar", titulo: "Todavía no hay meses")
                            .frame(maxWidth: .infinity).padding(.top, Diseno.hueco5)
                    default:
                        if let m = elMes { contenido(m, lector) }
                    }
                }
                .padding(.horizontal, Diseno.margen)
                .padding(.bottom, Diseno.hueco5)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .refreshable { fichas = [:]; await cargar(); await cargarFicha() }
        }
        .background { CampoJoya(joya: plataforma == "todo" ? .cobros : .de(plataforma)) }
        .environment(\.enCampo, true)
        .navigationTitle("Meses")
        .navigationSubtitle(Text(plataforma == "todo" ? "Todas las plataformas"
                                                      : Diseno.nombreDePlataforma(plataforma))
            .foregroundStyle(Marcador.apoyo))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarTitleMenu {
            Picker("Plataforma", selection: $plataforma) {
                Text("Todas las plataformas").tag("todo")
                ForEach(plataformas, id: \.clave) { p in Text(p.nombre).tag(p.clave) }
            }
        }
        .task(id: plataforma) {
            fichas = [:]
            await cargar()
        }
        .task(id: "\(plataforma)·\(elMes?.clave ?? "")") { await cargarFicha() }
    }

    @ViewBuilder
    private func contenido(_ m: Mes, _ lector: ScrollViewProxy) -> some View {
        HStack(alignment: .center, spacing: Diseno.hueco2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(m.titulo).font(.title.weight(.bold))
                Text(String(m.anio)).font(.title3).foregroundStyle(Marcador.apoyo)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .contentTransition(.interpolate)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Diseno.hueco1)
            FlechasDePeriodo(antes: indice > 0, despues: indice < meses.count - 1,
                             nombreAntes: "Mes anterior", nombreDespues: "Mes siguiente",
                             ir: { d in mover(d) })
        }
        .padding(.top, Diseno.hueco2)
        .id("arriba")

        VStack(alignment: .leading, spacing: 0) {
            Text("Ganado").font(.subheadline.weight(.semibold)).foregroundStyle(Marcador.apoyo)
            CifraDelMes(euros: m.euros)
        }
        .padding(.top, Diseno.hueco2)
        .accessibilityElement(children: .combine)

        ComparacionDelMes(mes: m, meses: meses)

        if let f = ficha {
            CobradoDelMes(ficha: f, enCurso: m.enCurso)
                .padding(.top, Diseno.hueco3)
                .transition(.opacity)
        }

        VStack(spacing: Diseno.hueco2) {
            ColumnasDeLoGanado(meses: ventana, medida: medida, tinte: tinte,
                            todo: plataforma == "todo", elegido: $elegido)
                .frame(height: 220)
            Picker("Medida", selection: $medida.animation(.spring(duration: 0.55, bounce: 0.2))) {
                ForEach(HistorialNuevo.Medida.allCases.filter { $0 != .hora || hayHoras }) { x in
                    Text(x.rawValue).tag(x)
                }
            }
            .pickerStyle(.segmented)
            .sensoryFeedback(.selection, trigger: medida)
        }
        .padding(.top, Diseno.hueco2)

        if !m.partes.isEmpty { partes(m).padding(.top, Diseno.hueco4) }

        datos(m).padding(.top, Diseno.hueco4)

        filas(m).padding(.top, Diseno.hueco3)

        if meses.count > 1 {
            Records(meses: meses, tinte: tinte) { clave in
                withAnimation(.smooth(duration: 0.45)) { lector.scrollTo("arriba", anchor: .top) }
                withAnimation(.spring(duration: 0.45, bounce: 0.25).delay(0.2)) { elegido = clave }
            }
            .padding(.top, Diseno.hueco2)
        }
    }

    private var ventana: [Mes] {
        let desde = max(0, min(indice, meses.count - 12))
        return Array(meses[desde..<min(desde + 12, meses.count)])
    }
    private var hayHoras: Bool { meses.contains { $0.porHora != nil } }

    private func mover(_ d: Int) {
        let i = indice + d
        guard meses.indices.contains(i) else { return }
        withAnimation(.spring(duration: 0.4, bounce: 0.2)) { elegido = meses[i].clave }
    }

    private func partes(_ m: Mes) -> some View {
        let total = max(m.partes.reduce(0) { $0 + $1.euros }, 0.01)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(m.partes, id: \.clave) { p in
                HStack(spacing: Diseno.hueco2) {
                    Circle().fill(Diseno.colorDePlataforma(p.clave).gradient).frame(width: 10, height: 10)
                    Text(p.nombre)
                    Spacer(minLength: Diseno.hueco1)
                    Text(Formato.euros(p.euros))
                        .font(.system(.body, design: .rounded).weight(.semibold)).monospacedDigit()
                        .contentTransition(.numericText(value: p.euros))
                    Text("\(Int((p.euros / total * 100).rounded())) %")
                        .font(.subheadline).monospacedDigit().foregroundStyle(Marcador.apoyo)
                        .frame(minWidth: 44, alignment: .trailing)
                }
                .frame(minHeight: 36)
                .accessibilityElement(children: .combine)
            }
            if m.partes.contains(where: { $0.clave == "tienda" }) && m.partes.count > 1 {
                
                Text("Las plataformas de tokens van sin comisiones. Tienda es lo que facturas.")
                    .font(.footnote).foregroundStyle(Marcador.apoyo)
                    .padding(.top, Diseno.hueco1)
            }
        }
    }

    private func datos(_ m: Mes) -> some View {
        Grid(alignment: .leading, horizontalSpacing: Diseno.hueco3, verticalSpacing: Diseno.hueco3) {
            GridRow {
                dato(Formato.euros(m.porDia), "al día")
                dato(m.porHora.map(Formato.euros) ?? "Sin medir",
                     m.horaParcial ? "por hora, en lo medido" : "por hora")
            }
            GridRow {
                dato(m.horas > 0 ? Formato.duracion(m.horas) : "Sin medir", "emitidas")
                dato("\(m.dias) \(m.dias == 1 ? "día" : "días")", "de \(m.diasDelMes)")
            }
            if plataforma != "todo", plataforma != "tienda", m.tokens > 0 {
                GridRow { dato(Formato.tokens(m.tokens, unidad: ""), "tokens") }
            }
        }
    }

    private func dato(_ valor: String, _ que: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(valor)
                .font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(que).font(.subheadline).foregroundStyle(Marcador.apoyo)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func filas(_ m: Mes) -> some View {
        VStack(spacing: 0) {
            if let f = ficha {
                Divider()
                NavigationLink {
                    CobrosDelMes(titulo: "Cobros de \(m.nombre)", cobros: f.cobros)
                } label: {
                    FilaDeDinero(icono: "eurosign", titulo: "Cobros de lo ganado",
                                 valor: "\(f.cobros.count)")
                }
                .buttonStyle(Hundirse())
                .disabled(f.cobros.isEmpty)
                Divider().padding(.leading, 34)
                NavigationLink {
                    EntroEnElBanco(mes: m.clave, plataforma: plataforma)
                } label: {
                    FilaDeDinero(icono: "building.columns.fill", titulo: "Entró en el banco",
                                 detalle: f.deOtroMes, valor: Formato.euros(f.banco))
                }
                .buttonStyle(Hundirse())
                Divider().padding(.leading, 34)
            }
            BotonPDF(ruta: "api/certificado?desde=\(m.clave)-01&hasta=\(m.clave)-\(String(format: "%02d", m.diasDelMes))",
                     nombre: "Ganancias \(m.nombre) \(m.anio).pdf",
                     titulo: "Certificado de \(m.nombre)")
                .id(m.clave)
                .padding(.top, Diseno.hueco3)
        }
    }

    private func cargar() async {
        do {
            let j = try await API.pedir("api/historial/\(plataforma)?todos=1", testigo: sesion.testigo)
            let nuevos = PantallaHistorial.leerMeses(j["meses"]).reversed() as [Mes]
            withAnimation(Diseno.suave) {
                meses = nuevos
                if elegido == nil, nuevos.contains(where: { $0.clave == mes }) { elegido = mes }
                estado = nuevos.isEmpty ? .vacio : .listo(true)
            }
        } catch {
            estado.fallar(error)
        }
        if plataformas.isEmpty, let j = try? await API.pedir("api/plataformas", testigo: sesion.testigo) {
            plataformas = ((j["lista"] as? [[String: Any]]) ?? []).compactMap {
                guard let c = $0["clave"] as? String, c != "todo" else { return nil }
                return (c, $0["nombre"] as? String ?? c)
            }
        }
    }

    private func cargarFicha() async {
        guard let m = elMes, fichas[m.clave] == nil else { return }
        let de = plataforma
        guard let j = try? await API.pedir("api/mes/\(m.clave)?plataforma=\(de)", testigo: sesion.testigo),
              de == plataforma else { return }
        withAnimation(Diseno.suave) { fichas[m.clave] = FichaDeCobros(j) }
    }
}

struct FichaDeCobros: Equatable {
    let mes: String
    let cobrado: Double
    let porLlegar: Double
    let cobros: [Cobro]
    let banco: Double

    init(_ j: [String: Any]) {
        func n(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
        mes = j["mes"] as? String ?? ""
        cobrado = n(j["cobrado"])
        porLlegar = n(j["por_llegar"])
        cobros = ((j["cobros"] as? [[String: Any]]) ?? []).map(Cobro.init)
        banco = n((j["banco"] as? [String: Any])?["euros"])
    }

    var deOtroMes: String {
        banco > 0.004 && abs(banco - cobrado) > 1 ? "Puede ser trabajo de otro mes" : ""
    }

    var ultimoCobro: String? { cobros.filter(\.llegado).map(\.fecha).max() }
}

struct CifraDelMes: View {
    let euros: Double
    @ScaledMetric(relativeTo: .largeTitle) private var tam: CGFloat = 56

    var body: some View {
        Text(Formato.euros(euros))
            .font(.system(size: min(tam, 80), weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText(value: euros))
            .lineLimit(1)
            .minimumScaleFactor(0.45)
            .chocableComoTexto(tamano: min(tam, 80))
    }
}

struct FlechasDePeriodo: View {
    let antes: Bool
    let despues: Bool
    var nombreAntes = "Anterior"
    var nombreDespues = "Siguiente"
    let ir: (Int) -> Void

    var body: some View {
        HStack(spacing: Diseno.hueco1) {
            boton("chevron.left", nombreAntes, antes, -1)
            boton("chevron.right", nombreDespues, despues, 1)
        }
    }

    private func boton(_ icono: String, _ nombre: String, _ activo: Bool, _ d: Int) -> some View {
        FlechaDePeriodo(icono: icono, nombre: nombre, activo: activo) { ir(d) }
    }
}

struct FlechaDePeriodo: View {
    let icono: String
    let nombre: String
    let activo: Bool
    let tocar: () -> Void

    var body: some View {
        Button(action: tocar) {
            Image(systemName: icono).fontWeight(.semibold).frame(width: 30, height: 30)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .disabled(!activo)
        .opacity(activo ? 1 : 0.4)
        .accessibilityLabel(nombre)
    }
}

struct FilaDeDinero: View {
    let icono: String
    let titulo: String
    var detalle: String = ""
    let valor: String
    var aviso = false

    var body: some View {
        HStack(spacing: Diseno.hueco2) {
            Image(systemName: icono)
                .font(.body.weight(.medium))
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(titulo).font(.body.weight(.semibold))
                if !detalle.isEmpty {
                    Text(detalle).font(.footnote).foregroundStyle(Marcador.apoyo)
                }
            }
            Spacer(minLength: Diseno.hueco1)
            if aviso {
                Image(systemName: "circle.fill").font(.system(size: 8)).foregroundStyle(Diseno.naranja)
                    .accessibilityHidden(true)
            }
            Text(valor)
                .font(.system(.subheadline, design: .rounded).weight(.medium))
                .monospacedDigit()
                .foregroundStyle(aviso ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Marcador.apoyo))
                .multilineTextAlignment(.trailing)
                .contentTransition(.numericText())
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Marcador.apoyo)
                .accessibilityHidden(true)
        }
        .foregroundStyle(Color.primary)
        .frame(minHeight: 54)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct ComparacionDelMes: View {
    typealias Mes = PantallaHistorial.Mes
    let mes: Mes
    let meses: [Mes]

    private var frente: (texto: String, sube: Bool)? {
        guard let i = meses.firstIndex(of: mes), i > 0, meses[i - 1].porDia > 0 else { return nil }
        let a = meses[i - 1]
        let r = (mes.porDia - a.porDia) / a.porDia * 100
        return ("\(r >= 0 ? "+" : "−")\(Int(abs(r).rounded())) % al día frente a \(a.nombre)", r >= 0)
    }

    private var puesto: String? {
        let comparables = meses.filter { !$0.pronto }.sorted { $0.porDia > $1.porDia }
        guard comparables.count > 1, let i = comparables.firstIndex(of: mes) else { return nil }
        return "\(i + 1).º de \(comparables.count)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Diseno.hueco1) { pastillas }
                VStack(alignment: .leading, spacing: 6) { pastillas }
            }
            if let r = mes.aEsteRitmo {
                Text("A este ritmo, \(Formato.eurosRedondos(r)) a fin de mes")
                    .font(.subheadline).foregroundStyle(Marcador.apoyo)
            }
        }
        .padding(.top, 6)
    }

    @ViewBuilder
    private var pastillas: some View {
        if let f = frente {
            let color = f.sube ? Diseno.verde : Diseno.rojo
            Label {
                Text(f.texto)
            } icon: {
                Image(systemName: f.sube ? "arrow.up.right" : "arrow.down.right").foregroundStyle(color)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(color.opacity(0.14), in: Capsule())
        }
        if let puesto {
            Text(puesto)
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Marcador.apoyo.opacity(0.14), in: Capsule())
                .accessibilityLabel("Puesto \(puesto), por lo que entra al día")
        }
    }
}

private struct CobradoDelMes: View {
    let ficha: FichaDeCobros
    let enCurso: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Diseno.hueco1) {
            BarraDelMes(llegado: ficha.cobrado, porLlegar: ficha.porLlegar)
                .accessibilityHidden(true)
            if ficha.porLlegar <= 0.004 {
                if ficha.cobrado > 0.004 {
                    HStack {
                        Label { Text("Todo cobrado").fontWeight(.semibold) } icon: { punto(lleno: true) }
                        Spacer()
                        if let u = ficha.ultimoCobro {
                            Text("el último, el \(Formato.diaCorto(u))").foregroundStyle(Marcador.apoyo)
                        }
                    }
                    .font(.subheadline)
                }
            } else {
                HStack(alignment: .top) {
                    parte("Cobrado", ficha.cobrado, lleno: true)
                    Spacer()
                    parte("Por llegar", ficha.porLlegar, lleno: false)
                }
            }
        }
    }

    private func parte(_ que: String, _ euros: Double, lleno: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Label { Text(que).foregroundStyle(Marcador.apoyo) } icon: { punto(lleno: lleno) }
                .font(.subheadline)
            Text(Formato.euros(euros))
                .font(.system(.headline, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText(value: euros))
        }
        .accessibilityElement(children: .combine)
    }

    private func punto(lleno: Bool) -> some View {
        Image(systemName: lleno ? "circle.fill" : "circle.dashed")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Diseno.verdeRelleno)
    }
}

private struct CobrosDelMes: View {
    let titulo: String
    let cobros: [Cobro]

    var body: some View {
        ScrollView {
            FilasDelMes(cobros: cobros)
                .padding(.horizontal, Diseno.margen)
                .padding(.vertical, Diseno.hueco2)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background { CampoJoya(joya: .cobros) }
        .navigationTitle(titulo)
        .navigationBarTitleDisplayMode(.inline)
    }
}
