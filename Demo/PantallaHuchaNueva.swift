import SwiftUI

struct PantallaHuchaNueva: View {
    @Environment(Sesion.self) private var sesion
    @Environment(Navegador.self) private var navegador
    @Environment(\.scenePhase) private var fase

    private static let cadaCuanto: Duration = .seconds(15)

    @ScaledMetric(relativeTo: .largeTitle) private var tamCifra: CGFloat = 76
    @Environment(\.dynamicTypeSize) private var letra

    @State private var objetivo: Double = 0
    @State private var saldo: Double = 0
    @State private var ahorroHoy: Double = 0
    @State private var noches = (guardadas: 0, parte: 0.0, faltan: 0.0)
    @State private var hoy: PantallaHucha.DiaHucha?
    @State private var ayer: PantallaHucha.DiaHucha?
    @State private var mes: PantallaHucha.MesHucha?
    @State private var meses: [PantallaHucha.MesCerrado] = []
    @State private var jornada: String?
    
    @State private var justo = false
    
    @State private var dias: [String: PantallaHucha.DiaHucha] = [:]

    @State private var diasPedidos = ""
    @State private var estado: Carga<Bool> = .cargando

    @State private var cobros: CobrosHucha?

    @State private var cobrosPedidos = false
    
    @State private var marcados: [CobrosHucha.Cobro] = []
    @State private var marcando: String?
    @State private var avisoCobros: (texto: String, bien: Bool)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch estado {
                case .cargando:
                    cabecera.redacted(reason: .placeholder)
                case .error(let qué):
                    Vacio(icono: "wifi.exclamationmark", titulo: "No se ha podido cargar", detalle: qué)
                default:
                    if objetivo <= 0 { sinObjetivo } else { contenido }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Diseno.margen)
            .padding(.bottom, Diseno.hueco4)
        }
        .fondoDeCampo(.cobros)
        .navigationTitle("Reserva")
        .navigationBarTitleDisplayMode(.inline)
        
        .onChange(of: navegador.ajustesAbiertos) { _, abiertos in
            guard !abiertos else { return }
            diasPedidos = ""
            Task { await cargar() }
        }
        .refreshable {
            diasPedidos = ""
            await cargar()
        }
        .task(id: fase) {
            guard fase == .active else { return }
            await vigilar()
        }
    }

    private var sinObjetivo: some View {
        VStack(spacing: Diseno.hueco3) {
            PerlasDeNoches(guardadas: 0, parte: 0)
            Text("Sin objetivo").font(.headline)
            Button("Poner un objetivo") { navegador.abrirAjustes(.reserva) }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .rellenoDelTema(nil)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Diseno.hueco4)
    }

    @ViewBuilder
    private var contenido: some View {
        cabecera
        if let m = mes { delMes(m).padding(.top, Diseno.hueco3) }
        if cobrosPedidos {
            if let c = cobros, c.hayObjetivo { apartar(c).padding(.top, Diseno.hueco2) }
            ultimosDias.padding(.top, Diseno.hueco2)
            if !meses.isEmpty { MesesHucha(meses: meses).padding(.top, Diseno.hueco2) }
        }
    }

    private var cabecera: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Formato.euros(saldo))
                .font(.system(size: tamCifra, weight: .bold, design: .rounded))
                .foregroundStyle(saldo < 0 ? Diseno.rojoEnCampo : Color.primary)
                .monospacedDigit()
                .contentTransition(.numericText(value: saldo))
                .minimumScaleFactor(0.4)
                .lineLimit(1)
            Group {
                if saldo < 0 {
                    
                    Text("por debajo de tu objetivo · faltan \(Formato.euros(noches.faltan)) para una noche")
                } else if let m = mes, m.arrastre > 0.004 {
                    Text("\(Formato.euros(m.arrastre)) vinieron de \(CobrosHucha.nombreDelMes(MesesGasto.sumar(m.mes, -1)))")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.apoyo)
            .monospacedDigit()

            PerlasDeNoches(guardadas: noches.guardadas, parte: noches.parte)
                .padding(.top, Diseno.hueco3)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: Diseno.hueco2) {
                    fraseDeNoches
                    Spacer(minLength: 0)
                    pastillaDelObjetivo
                }
                VStack(alignment: .leading, spacing: Diseno.hueco1) { fraseDeNoches; pastillaDelObjetivo }
            }
            .padding(.top, Diseno.hueco1)
        }
        .animation(Diseno.cifra, value: saldo)
    }

    private var fraseDeNoches: Text {
        switch noches.guardadas {
        case 0: Text("**Ninguna noche** guardada")
        case 1: Text("**1 noche** de descanso guardada")
        default: Text("**\(noches.guardadas) noches** de descanso guardadas")
        }
    }

    private var pastillaDelObjetivo: some View {
        Button { navegador.abrirAjustes(.reserva) } label: {
            HStack(spacing: 5) {
                Text("\(Formato.eurosJustos(objetivo)) al día").monospacedDigit()
                Image(systemName: "chevron.right").imageScale(.small)
            }
            .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.glass)
        .frame(minHeight: 44)
        .fixedSize()
        .accessibilityLabel("Objetivo: \(Formato.eurosJustos(objetivo)) al día")
        .accessibilityHint("Abre sus ajustes")
    }

    private func delMes(_ m: PantallaHucha.MesHucha) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TituloDeSeccion(texto: CobrosHucha.nombreDelMes(m.mes).capitalized,
                            dato: m.diasQueQuedan == 0 ? "cerrado"
                                : m.diasQueQuedan == 1 ? "queda 1 día" : "quedan \(m.diasQueQuedan) días")
            Text(ritmo(m))
                .font(.body.weight(.semibold))
                .foregroundStyle(m.porDelante < -0.5 ? Diseno.rojoEnCampo : Diseno.verdeEnCampo)
                .monospacedDigit()
                .contentTransition(.numericText(value: m.porDelante))
                .padding(.top, 4)
            BarraDelRitmo(ganado: m.ganado, tocaba: m.objetivoHastaHoy, objetivo: m.objetivoMes)
                .padding(.top, Diseno.hueco1)
            NavigationLink {
                PantallaCalendarioHuchaNueva()
            } label: {
                HStack(spacing: Diseno.hueco2) {
                    Image(systemName: "calendar").font(.body.weight(.medium)).frame(width: 22)
                        .accessibilityHidden(true)
                    Text("Calendario").font(.body.weight(.semibold)).fixedSize()
                    Spacer(minLength: Diseno.hueco2)
                    
                    if !letra.isAccessibilitySize {
                        TiraDelMes(mes: m.mes, dias: dias, hoy: jornada).frame(maxWidth: 217)
                    }
                    flecha
                }
                .frame(minHeight: 56)
                .contentShape(.rect)
            }
            .buttonStyle(Hundirse())
            .padding(.top, Diseno.hueco1)
            Divider()
        }
        .animation(Diseno.cifra, value: m)
    }

    private func ritmo(_ m: PantallaHucha.MesHucha) -> String {
        if abs(m.porDelante) < 0.5 { return "Vas justo al ritmo" }
        if m.porDelante > 0 { return "Vas \(Formato.eurosRedondos(m.porDelante)) por delante" }
        let detras = "\(Formato.eurosRedondos(-m.porDelante)) por detrás"
        return justo ? "El mes va justo: \(detras)" : "Vas \(detras)"
    }

    private var flecha: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.apoyo)
            .accessibilityHidden(true)
    }

    private func porApartar(_ c: CobrosHucha) -> [CobrosHucha.Cobro] {
        let piden = Set(c.piden.map(\.id))
        return (c.piden + marcados.filter { !piden.contains($0.id) })
            .sorted { ($0.fecha, $0.id) < ($1.fecha, $1.id) }
    }

    @ViewBuilder
    private func apartar(_ c: CobrosHucha) -> some View {
        let filas = porApartar(c)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Apartar").font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Diseno.hueco2)
                if c.pendienteTotal > 0.004 {
                    Text(Formato.euros(c.pendienteTotal))
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .foregroundStyle(Diseno.azulEnCampo)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: c.pendienteTotal))
                        .transition(.opacity)
                } else if c.yaLlegado > 0.004 || !filas.isEmpty {
                    Label("Todo apartado", systemImage: "checkmark.seal.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Diseno.verdeEnCampo)
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                } else {
                    Text("Nada que apartar").font(.subheadline.weight(.medium)).foregroundStyle(.apoyo)
                }
            }
            .padding(.top, Diseno.hueco3)
            if c.sobra > 0.004 {
                
                Text("Puedes sacar \(Formato.euros(c.sobra))")
                    .font(.subheadline.weight(.medium)).monospacedDigit()
                    .foregroundStyle(Diseno.naranjaEnCampo)
            }
            if let avisoCobros { Banda(avisoCobros).padding(.top, Diseno.hueco1) }
            ForEach(filas) { f in
                FilaPorApartar(cobro: f, mesActual: c.mes, trabajando: marcando == f.id) {
                    Task { await marcar(f) }
                }
                Divider().padding(.leading, 22)
            }
            siguiente(c)
            NavigationLink { PantallaApartado() } label: {
                HStack(spacing: Diseno.hueco2) {
                    Image(systemName: "checkmark.circle.fill").font(.title3)
                        .foregroundStyle(.white, Diseno.verdeRelleno).frame(width: 22)
                        .accessibilityHidden(true)
                    Text("Ya apartado").font(.body.weight(.semibold))
                    Spacer(minLength: Diseno.hueco1)
                    Text(Formato.euros(c.apartado))
                        .font(.system(.body, design: .rounded).weight(.bold)).monospacedDigit()
                        .contentTransition(.numericText(value: c.apartado))
                    Text("en \(CobrosHucha.nombreDelMes(c.mes))").foregroundStyle(.apoyo)
                    flecha
                }
                .frame(minHeight: 56)
                .contentShape(.rect)
            }
            .buttonStyle(Hundirse())
        }
        .animation(.snappy, value: c)
    }

    @ViewBuilder
    private func siguiente(_ c: CobrosHucha) -> some View {
        let esperado = c.cobros.filter { !$0.llegado && $0.tipo != "juntando" && !$0.fecha.isEmpty }
            .min { $0.fecha < $1.fecha }
        let juntando = c.cobros.first { $0.tipo == "juntando" && $0.faltaUSD > 0 }
        if let s = esperado ?? juntando {
            HStack(alignment: .firstTextBaseline, spacing: Diseno.hueco2) {
                Circle().strokeBorder(Diseno.colorDePlataforma(s.plataforma), lineWidth: 2)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Diseno.nombreDePlataforma(s.plataforma)).font(.body.weight(.semibold))
                    Group {
                        if s.tipo == "juntando" {
                            Text("Faltan \(Formato.eurosRedondos(s.faltaUSD).replacingOccurrences(of: "€", with: "$")) para cobrar")
                        } else {
                            Text("Se espera el \(Fechas.larga(s.fecha)) · \(s.estimado ? "≈ " : "")\(Formato.euros(s.euros))")
                        }
                    }
                    .font(.footnote).monospacedDigit()
                }
                .foregroundStyle(.apoyo)
            }
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .accessibilityElement(children: .combine)
            Divider()
        }
    }

    private var ultimos: [(dia: PantallaHucha.DiaHucha, titulo: String)] {
        var r: [(dia: PantallaHucha.DiaHucha, titulo: String)] = []
        if let hoy { r.append((hoy, "Hoy")) }
        func con(_ d: PantallaHucha.DiaHucha) {
            r.append((d, "\(Fechas.diaDeLaSemana(d.fecha).capitalized) \(Int(d.fecha.suffix(2)) ?? 0)"))
        }
        if let ayer {
            con(ayer)
            if let otro = dias[Fechas.mas(ayer.fecha, -1)], otro.cerrado { con(otro) }
        }
        return r
    }

    @ViewBuilder
    private var ultimosDias: some View {
        let lista = ultimos
        if !lista.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                TituloDeSeccion(texto: "Últimos días")
                ForEach(Array(lista.enumerated()), id: \.element.dia.fecha) { i, x in
                    if i > 0 { Divider().padding(.leading, 56) }
                    FilaDelDia(dia: x.dia, titulo: x.titulo, objetivoPorDefecto: objetivo,
                               ahorra: i == 0 && !x.dia.cerrado ? ahorroHoy : 0)
                }
            }
        }
    }

    private func vigilar() async {
        await cargar()
        var seguidos = 0
        while !Task.isCancelled && fase == .active {
            try? await Task.sleep(for: Self.cadaCuanto)
            if Task.isCancelled { return }
            do {
                try await pedirYPintar()
                seguidos = 0
            } catch API.Fallo.sinTestigo {
                return
            } catch {
                seguidos += 1
                if seguidos >= 10 { return }
            }
        }
    }

    private func cargar() async {
        do {
            try await pedirYPintar()
        } catch is CancellationError {
            return
        } catch {
            if (error as NSError).code == NSURLErrorCancelled { return }
            estado.fallar(error)
        }
    }

    private func pedirYPintar() async throws {
        let j = try await API.pedir("api/hucha", testigo: sesion.testigo)
        objetivo = (j["objetivo"] as? Double) ?? 0
        saldo = (j["saldo"] as? Double) ?? 0
        ahorroHoy = (j["ahorro_porcentaje"] as? Double ?? 0) > 0 ? (j["ahorro_hoy"] as? Double) ?? 0 : 0
        if let n = j["noches"] as? [String: Any] {
            noches = (n["guardadas"] as? Int ?? 0, (n["parte"] as? NSNumber)?.doubleValue ?? 0,
                      (n["faltan"] as? NSNumber)?.doubleValue ?? 0)
        }
        hoy = (j["hoy"] as? [String: Any]).flatMap(PantallaHucha.DiaHucha.init)
        ayer = (j["ayer"] as? [String: Any]).flatMap(PantallaHucha.DiaHucha.init)
        jornada = j["jornada"] as? String
        if let m = j["mes"] as? [String: Any] {
            mes = PantallaHucha.MesHucha(mes: m["mes"] as? String ?? "",
                                         diasHechos: m["dias_hechos"] as? Int ?? 0,
                                         diasQueQuedan: m["dias_que_quedan"] as? Int ?? 0,
                                         ganado: m["ganado"] as? Double ?? 0,
                                         objetivoHastaHoy: m["objetivo_hasta_hoy"] as? Double ?? 0,
                                         objetivoMes: m["objetivo_mes"] as? Double ?? 0,
                                         arrastre: (m["arrastre"] as? NSNumber)?.doubleValue ?? 0,
                                         porDelante: (m["por_delante"] as? NSNumber)?.doubleValue ?? 0)
        }
        meses = ((j["meses"] as? [[String: Any]]) ?? []).map {
            PantallaHucha.MesCerrado(mes: $0["mes"] as? String ?? "",
                                     saldoFinal: $0["saldo_final"] as? Double ?? 0,
                                     ganado: $0["ganado"] as? Double ?? 0,
                                     objetivoMes: $0["objetivo_mes"] as? Double ?? 0,
                                     pasa: ($0["pasa"] as? NSNumber)?.doubleValue ?? 0)
        }
        estado = .listo(true)
        
        if let m = mes?.mes, diasPedidos != "\(m)|\(jornada ?? "")" {
            if (try? await pedirDias()) != nil { diasPedidos = "\(m)|\(jornada ?? "")" }
        }
        try? await pedirCobros()
        cobrosPedidos = true
        if let m = mes, m.porDelante < -0.5 {
            let p = try? await API.pedir("api/prevision?regla=reserva", testigo: sesion.testigo)
            justo = (p?["estado"] as? String) == "riesgo"
        } else {
            justo = false
        }
    }

    private func pedirDias() async throws {
        guard let m = mes?.mes, let año = Int(m.prefix(4)) else { return }
        let j = try await API.pedir("api/hucha/calendario/\(año)", testigo: sesion.testigo)
        let lista = ((j["dias"] as? [[String: Any]]) ?? []).compactMap(PantallaHucha.DiaHucha.init)
        dias = Dictionary(lista.filter { $0.fecha.hasPrefix(m) }.map { ($0.fecha, $0) },
                          uniquingKeysWith: { _, b in b })
    }

    private func pedirCobros() async throws {
        
        cobros = CobrosHucha(try await API.pedir("api/hucha/cobros?falta_mas=1", testigo: sesion.testigo))
    }

    private func marcar(_ c: CobrosHucha.Cobro) async {
        let desmarcar = c.apartado && c.faltaMas <= 0.004
        marcando = c.id
        defer { marcando = nil }
        do {
            let r = try await API.pedir("api/hucha/apartar", metodo: "POST",
                                        cuerpo: ["id": c.id, "apartado": !desmarcar],
                                        testigo: sesion.testigo)
            guard r["ok"] as? Bool ?? false else {
                avisoCobros = (r["mensaje"] as? String ?? "No se ha podido marcar.", false)
                try? await pedirCobros()
                return
            }
            avisoCobros = nil
            marcados.removeAll { $0.id == c.id }
            if !desmarcar {
                var hecho = c
                hecho.paraLaHucha = (c.paraLaHucha ?? 0) + (c.apartado ? c.faltaMas : 0)
                hecho.apartado = true
                hecho.faltaMas = 0
                marcados.append(hecho)
            }
            try? await pedirCobros()
        } catch {
            avisoCobros = (error.localizedDescription, false)
        }
    }
}
