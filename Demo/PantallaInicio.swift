import SwiftUI

struct PantallaInicio: View {
    @Environment(Sesion.self) private var sesion

    #if MAQUETA
    @State private var plataforma = Maqueta.plataforma ?? "todo"
    @State private var periodo = Maqueta.periodo ?? "mes"
    #else
    @State private var plataforma = "todo"
    @State private var periodo = "mes"
    #endif

    @Environment(EstadoPanel.self) private var panelBeta
    
    @Environment(\.fondoDelCerrojoDetras) private var fondoDelCerrojoDetras

    @State private var plataformas: [(clave: String, nombre: String, aMano: Bool)] = []

    @State private var cobrados: [String: Double] = [:]
    
    @State private var series: [String: SerieCobrado] = [:]

    @State private var rastreando = false
    
    @State private var soltado = Date.distantPast
    
    @State private var altoVisible: CGFloat = 0

    @State private var todasEnMemoria: [String: [String: Any]] = [:]
    @State private var ordenCarrusel: [String] = []
    @State private var tokens = 0
    @State private var horas: Double = 0
    
    @State private var enDinero = false
    @State private var enDirecto = false
    @State private var medias: Medias?
    @State private var estado: Carga<Bool> = .cargando

    @State private var relojSala: Task<Void, Never>?
    
    @State private var prevision: PrevisionHoy?
    
    @State private var anchoDePantalla: CGFloat = 0

    @State private var reservaMes: ReservaMes?
    
    @State private var diaElegido: Int?
    
    @State private var previsionAbierta = false
    
    @Namespace private var espacioPrevision
    private static let idPrevision = "prevision"

    @State private var relojPrevision: Task<Void, Never>?

    @State private var recargaPeriodo: Task<Void, Never>?

    @State private var periodoCargado = "mes"

    #if MAQUETA
    @State private var atras = Maqueta.atras
    #else
    @State private var atras = 0
    #endif
    @State private var visto = PeriodoVisto()

    struct PeriodoVisto: Equatable {
        var atras = 0
        var desde = ""
        var hasta = ""
        var hayAntes = false

        init() {}
        init(_ j: Any?) {
            guard let p = j as? [String: Any] else { return }
            atras = p["atras"] as? Int ?? 0
            desde = p["desde"] as? String ?? ""
            hasta = p["hasta"] as? String ?? ""
            hayAntes = p["hay_antes"] as? Bool ?? false
        }
    }
    @Environment(\.scenePhase) private var fase
    
    @Environment(\.colorScheme) private var modo
    @Environment(\.tema) private var tema
    @ScaledMetric(relativeTo: .title) private var tamPeriodo: CGFloat = 26

    struct Medias: Equatable {
        let alMes: Double?
        let tendenciaMes: Tendencia?
    }

    @State private var deMemoria = false

    init() {
        #if !MAQUETA
        
        let m = MemoriaDeInicio.compartida
        guard let c = m.cifras["mes"] else { return }
        _todasEnMemoria = State(initialValue: c.todas)
        _ordenCarrusel = State(initialValue: c.orden)
        _cobrados = State(initialValue: c.cobrados)
        _series = State(initialValue: c.series)
        _plataformas = State(initialValue: m.plataformas)
        _prevision = State(initialValue: m.prevision)
        _reservaMes = State(initialValue: m.reservaMes)
        _estado = State(initialValue: .listo(true))
        _deMemoria = State(initialValue: true)
        #endif
    }

    private var esTokens: Bool { esTokensDe(plataforma) }

    private func esTokensDe(_ clave: String) -> Bool {
        clave != "tienda" && clave != "todo"
    }

    var body: some View {
        ZStack {
            ScrollView {
                marcador
            }

            .refreshable { await cargar() }
            .scrollDisabled(rastreando)
            .modifier(BordeDeArribaSuave(activo: true))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { altoVisible = $0 }
        }
        .background { fondoDeInicio }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { anchoDePantalla = $0 }
        
        .navigationTitle(tituloBarra)
        .navigationBarTitleDisplayMode(tituloBarra.isEmpty ? .inline : .large)
        .toolbar {

            if let p = prevision, p.noche != nil {
                ToolbarItem(placement: .principal) {
                    CapsulaPrevision(p: p, anchoMaximo: CapsulaPrevision.anchoCentrado(en: anchoDePantalla)) {
                        previsionAbierta = true
                    }
                        .llegaComoElIPhone()
                        
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { x in
                            panelBeta.bordeDeLaCapsula = x
                        }
                }

                .sharedBackgroundVisibility(.hidden)
                
                .matchedTransitionSource(id: Self.idPrevision, in: espacioPrevision)
            }
            AvatarEnLaBarra()
        }

        .sheet(isPresented: $previsionAbierta) {
            if let p = prevision {
                HojaPrevision(p: p)
                    .hojaQueChoca()
                    .navigationTransition(.zoom(sourceID: Self.idPrevision, in: espacioPrevision))
            }
        }
        .task {
            if let otro = SelectorPeriodo.periodo(para: plataforma, desde: periodo) {
                periodo = otro
            }

            if deMemoria {
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { aplicarPlataforma() }
            }
            await cargar()
            #if MAQUETA

            if Maqueta.abrirPrevision {
                try? await Task.sleep(for: .seconds(1))
                previsionAbierta = true
            }
            if Maqueta.abrirPanel {
                if let p = Maqueta.progresoPanel {
                    panelBeta.seguir(p)
                } else {
                    panelBeta.abierto = true
                }
            }
            #endif
        }
        #if MAQUETA
        
        .navigationDestination(isPresented: .constant(Maqueta.pantalla != nil)) {
            Maqueta.vistaDeInicio()
        }
        #endif
        .onChange(of: fase) { _, nueva in
            
            if nueva == .active {
                arrancarReloj()

                Task { await renovarPrevision() }
                arrancarRelojPrevision()
            } else {
                pararReloj()
                pararRelojPrevision()
            }
        }
        .onDisappear {
            pararReloj()
            pararRelojPrevision()
            recargaPeriodo?.cancel()
        }
    }

    private var tituloBarra: String { "" }

    private func cambiarA(_ clave: String) {
        plataforma = clave

        if let otro = SelectorPeriodo.periodo(para: clave, desde: periodo) {
            periodo = otro
            pedirRecarga()
        }
        aplicarPlataforma()
        arrancarReloj()
    }

    private func nombreDe(_ clave: String) -> String {
        plataformas.first { $0.clave == clave }?.nombre ?? clave.capitalized
    }

    private func resumenDe(_ clave: String) -> [String: Any]? {
        todasEnMemoria[clave]?["c"] as? [String: Any]
    }

    @ViewBuilder
    private var accesos: some View {
        if plataforma != "todo" {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Diseno.hueco2) {
                    if plataforma == "tienda" {
                        AccesoHeroe(icono: "list.bullet.rectangle", titulo: "Pedidos") { PantallaPedidos() }
                        AccesoHeroe(icono: "person.2", titulo: "Clientes") { PantallaClientes() }
                    } else {
                        
                        if plataforma != "plataforma1" {
                            AccesoHeroe(icono: "square.and.pencil", titulo: "Apuntar") {
                                PantallaManual(clave: plataforma)
                            }
                        }
                        AccesoHeroe(icono: "list.bullet.rectangle", titulo: "Detalle") {
                            PantallaDetalleP1(periodo: periodo, plataforma: plataforma)
                        }
                        if plataforma == "plataforma1" {
                            AccesoHeroe(icono: "video.fill", titulo: "Encargos") { PantallaEncargosBalanza() }
                        }
                    }
                }
                .padding(.horizontal, Diseno.margen)
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
            .modifier(BordeQueSigue())
            .padding(.top, Diseno.hueco1)
        }
    }

    private func pedirRecarga() {
        recargaPeriodo?.cancel()
        recargaPeriodo = Task {
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            await cargar(todo: false)
        }
    }

    private func cargar(todo entero: Bool = true) async {

        let pedido = periodo
        let pedidoAtras = atras
        do {
            async let lista = API.pedir("api/plataformas", testigo: sesion.testigo)
            
            async let hucha = API.pedir("api/hucha", testigo: sesion.testigo)

            async let previsionNueva = pedirPrevisionSi(entero)

            let todo = try await API.pedir(
                "api/inicio?plataforma=todas&periodo=\(pedido)" + (pedidoAtras > 0 ? "&atras=\(pedidoAtras)" : ""),
                testigo: sesion.testigo)

            guard pedido == periodo, pedidoAtras == atras else { return }
            let nuevaPrevision = await previsionNueva

            if case .listo = estado {
                await Llegada.esperarQueAcabe()
                guard pedido == periodo, pedidoAtras == atras else { return }
            }
            let todas = (todo["todas"] as? [String: [String: Any]]) ?? [:]
            ordenCarrusel = (todo["orden"] as? [String]) ?? []

            let cambio = Transaction(animation: pedido != periodoCargado || pedidoAtras != visto.atras ? Diseno.suave : Diseno.cifra)
            withTransaction(cambio) {
                cobrados = todas.mapValues { cobradoDe($0) }
                
                series = todas.compactMapValues { SerieCobrado($0["serie_meses"]) ?? SerieCobrado($0["serie"]) }
                todasEnMemoria = todas
                periodoCargado = pedido
                visto = PeriodoVisto(todo["periodo"])
                if let p = nuevaPrevision { prevision = p }
                aplicarPlataforma()
            }

            if let l = try? await lista {
                plataformas = ((l["lista"] as? [[String: Any]]) ?? []).map {
                    (clave: $0["clave"] as? String ?? "",
                     nombre: $0["nombre"] as? String ?? "",
                     aMano: $0["a_mano"] as? Bool ?? false)
                }
            }
            if let h = try? await hucha {
                withAnimation(Diseno.suave) { reservaMes = ReservaMes(h) }
            }
            estado = .listo(true)
            recordar()
            arrancarReloj()
            arrancarRelojPrevision()
        } catch is CancellationError {

            return
        } catch {
            if (error as NSError).code == NSURLErrorCancelled { return }
            estado.fallar(error)

            if case .listo = estado, pedido == periodo, pedidoAtras == atras {
                if periodo != periodoCargado { periodo = periodoCargado }
                if atras != visto.atras { atras = visto.atras }
            }
        }
    }

    private func recordar() {
        
        guard visto.atras == 0 else { return }
        let m = MemoriaDeInicio.compartida
        m.cifras[periodoCargado] = .init(
            todas: todasEnMemoria, orden: ordenCarrusel, cobrados: cobrados, series: series)
        m.plataformas = plataformas
        m.prevision = prevision
        m.reservaMes = reservaMes
    }

    private func aplicarPlataforma() {
        let j = todasEnMemoria[plataforma] ?? [:]
        let c = j["c"] as? [String: Any]
        tokens = c?["tokens"] as? Int ?? 0
        horas = c?["horas"] as? Double ?? 0
        enDinero = c?["en_dinero"] as? Bool ?? false
        enDirecto = (c?["directo"] as? [String: Any])?["si"] as? Bool ?? false
        
        if let m = c?["medias"] as? [String: Any] {
            medias = Medias(alMes: (m["hay_mes"] as? Bool ?? false) ? m["al_mes"] as? Double : nil,
                            tendenciaMes: Tendencia((m["tendencias"] as? [String: Any])?["mes"] as? [String: Any]))
        } else if let m = (j["junto"] as? [String: Any])?["medias"] as? [String: Any] {
            medias = Medias(alMes: m["al_mes"] as? Double, tendenciaMes: nil)
        } else {
            medias = nil
        }
    }

    private func cobradoDe(_ j: [String: Any]) -> Double {
        for clave in ["c", "junto", "tienda"] {
            if let sub = j[clave] as? [String: Any], let e = sub["euros"] as? Double {
                return e
            }
        }
        return 0
    }

    private func arrancarReloj() {
        pararReloj()
        guard plataforma == "plataforma1" || (plataforma == "todo") else { return }
        relojSala = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { return }
                guard let j = try? await API.pedir("api/sala", testigo: sesion.testigo) else {
                    continue      
                }
                let emitiendo = j["en_directo"] as? Bool ?? false
                if emitiendo != enDirecto {
                    enDirecto = emitiendo
                    
                    Task { await renovarPrevision() }
                }
            }
        }
    }

    private func pararReloj() {
        relojSala?.cancel()
        relojSala = nil
    }

    private func pedirPrevision() async -> PrevisionHoy? {

        guard let j = try? await API.pedir("api/prevision?regla=reserva", testigo: sesion.testigo) else { return nil }
        
        PuenteWidget.guardar(prevision: j)
        return PrevisionHoy(j)
    }

    private func pedirPrevisionSi(_ pedir: Bool) async -> PrevisionHoy? {
        pedir ? await pedirPrevision() : nil
    }

    private func renovarPrevision() async {
        guard let p = await pedirPrevision(), p != prevision else { return }
        await Llegada.esperarQueAcabe()
        withAnimation(Diseno.suave) { prevision = p }
        MemoriaDeInicio.compartida.prevision = p
    }

    private func arrancarRelojPrevision() {
        relojPrevision?.cancel()
        relojPrevision = Task {
            while !Task.isCancelled {
                let enDirecto = prevision?.hoy.emitiendo ?? false
                try? await Task.sleep(for: .seconds(enDirecto ? 20 : 60))
                if Task.isCancelled { return }
                await renovarPrevision()
            }
        }
    }

    private func pararRelojPrevision() {
        relojPrevision?.cancel()
        relojPrevision = nil
    }
}

struct ReservaMes: Equatable {
    let jornada: String
    let objetivoDia: Double
    let objetivoMes: Double

    let porDelante: Double
    
    let faltaHoy: Double
    let extraHoy: Double
    
    let pedia: [String: Double]
    let diasMes: Int

    init?(_ h: [String: Any]) {
        guard let m = h["mes"] as? [String: Any] else { return nil }
        func n(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
        jornada = h["jornada"] as? String ?? ""
        objetivoDia = n(m["objetivo_diario"])
        objetivoMes = n(m["objetivo_mes"])
        porDelante = (m["por_delante"] as? NSNumber)?.doubleValue ?? n(m["saldo"])
        faltaHoy = n(m["falta_hoy"])
        extraHoy = max(0, n(m["saldo"]) - n(m["saldo_cerrado"]))
        pedia = Dictionary(((h["meses"] as? [[String: Any]]) ?? []).compactMap { x in
            guard let mes = x["mes"] as? String else { return nil }
            return (mes, n(x["objetivo_mes"]))
        }, uniquingKeysWith: { a, _ in a })

        diasMes = ((m["dias_hechos"] as? NSNumber)?.intValue ?? 0)
            + ((m["dias_que_quedan"] as? NSNumber)?.intValue ?? 0)
    }
}

extension PantallaInicio {
    
    @ViewBuilder
    var marcador: some View {
        if case .error(let qué) = estado {
            Tarjeta { Vacio(icono: "wifi.exclamationmark", titulo: "No se ha podido cargar", detalle: qué) }
                .padding(.horizontal, Diseno.margen)
                .padding(.top, Diseno.hueco3)
        } else {
            let cargando: Bool = { if case .cargando = estado { return true } else { return false } }()
            VStack(alignment: .leading, spacing: 0) {
                cabeceraMarcador
                    
                    .fixedSize(horizontal: false, vertical: true)
                    .redacted(reason: cargando ? .placeholder : [])
                relieve
                    .frame(minHeight: 200, maxHeight: .infinity)
                    .contentShape(.rect)
                    .simultaneousGesture(deslizarEquipo)
                    .llegaComoElIPhone()
                VStack(alignment: .leading, spacing: 0) {
                    ejeDeAbajo
                    accesos

                    SelectorPeriodo(periodo: $periodo, semanal: plataforma == "plataforma2") { _ in
                        diaElegido = nil
                        if atras != visto.atras || periodo != periodoCargado { atras = 0 }
                        pedirRecarga()
                    }
                    .padding(.horizontal, Diseno.margen)
                    .padding(.top, Diseno.hueco2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .llegaComoElIPhone()
            }
            .padding(.bottom, Diseno.hueco3)

            .frame(minHeight: altoVisible, alignment: .top)
            .sensoryFeedback(.selection, trigger: plataforma)
            .sensoryFeedback(.selection, trigger: diaElegido) { _, nuevo in nuevo != nil }
        }
    }

    @ViewBuilder
    var fondoDeInicio: some View {
        ZStack {
            CampoDeColor(plataforma: plataforma, enDirecto: enDirectoAhora)
                .id(plataforma)
                .transition(.opacity)
        }
        .animation(.smooth(duration: 0.7), value: plataforma)
        
        .overlay {
            if let queda = fondoDelCerrojoDetras {
                CaraDelCerrojo.ahora().opacity(queda)
            }
        }
    }

    private var cabeceraMarcador: some View {
        VStack(alignment: .leading, spacing: 0) {
            
            EquiposDeCristal(equipos: equiposDelMarcador, elegido: plataforma) { elegirEquipo($0) }
                .llegaComoElIPhone()
                .padding(.top, Diseno.hueco1)

            VStack(alignment: .leading, spacing: 0) {
                filaDelPeriodo
                    .llegaComoElIPhone()
                CifraMarcador(euros: cifraDelMarcador, grande: true)
                    .llegaComoElIPhone()
                    .padding(.top, -6)
                    .padding(.bottom, -8)
                if let linea = lineaDeApoyo {
                    Text(linea)
                        .font(.body)
                        .foregroundStyle(Marcador.apoyo)
                        .monospacedDigit()
                        .contentTransition(.interpolate)
                        .chocableComoTexto(tamano: 17, reacciona: false)
                        .llegaComoElIPhone()
                }
                if let c = cintaDelPeriodo, visto.atras == 0 {
                    filaDelRitmo(dia: c.dia, de: c.valores.count)
                        .llegaComoElIPhone()
                        .padding(.top, Diseno.hueco2)
                }
            }
            .padding(.horizontal, Diseno.margen)
            .padding(.top, Diseno.hueco3)
            .contentShape(.rect)
            .simultaneousGesture(deslizarEquipo)
        }
    }

    private var equiposDelMarcador: [(clave: String, nombre: String)] {
        let resto = ordenCarrusel.filter { $0 != "todo" }
        return (["todo"] + resto).map { ($0, $0 == "todo" ? "Todo" : nombreDe($0)) }
    }

    private func elegirEquipo(_ clave: String) {
        guard clave != plataforma else { return }
        diaElegido = nil
        withAnimation(.smooth(duration: 0.6)) { cambiarA(clave) }
    }

    private var deslizarEquipo: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { v in
                let dx = v.translation.width
                guard abs(dx) > 70, abs(dx) > abs(v.translation.height) * 1.5, !rastreando,
                      Date().timeIntervalSince(soltado) > 0.3 else { return }
                let lista = equiposDelMarcador.map(\.clave)
                guard let i = lista.firstIndex(of: plataforma), !lista.isEmpty else { return }
                let siguiente = (i + (dx < 0 ? 1 : lista.count - 1)) % lista.count
                elegirEquipo(lista[siguiente])
            }
    }

    private var enDirectoAhora: Bool { enDirecto || (prevision?.hoy.emitiendo ?? false) }

    private var cifraDelMarcador: Double {
        if let i = diaElegido, let s = series[plataforma], s.puntos.indices.contains(i) {
            return s.puntos[i].euros
        }
        return cobrados[plataforma] ?? 0
    }

    private var filaDelPeriodo: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Diseno.hueco1) {
                periodoConFlechas
                Spacer(minLength: Diseno.hueco1)
                botonMeses
            }
            VStack(alignment: .leading, spacing: Diseno.hueco1) {
                periodoConFlechas
                botonMeses
            }
        }
        .frame(minHeight: 44)
    }

    private var periodoConFlechas: some View {
        let conFlechas = periodo != "total"
        return HStack(alignment: .center, spacing: Diseno.hueco1 + 2) {
            if conFlechas {
                FlechaDePeriodo(icono: "chevron.left", nombre: "Anterior", activo: visto.hayAntes) { mover(1) }
                    .opacity(diaElegido == nil ? 1 : 0)
            }
            Text(nombreDelPeriodo)
                .font(.system(size: min(tamPeriodo, 36), weight: .bold))
                .contentTransition(.interpolate)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            if conFlechas {
                FlechaDePeriodo(icono: "chevron.right", nombre: "Siguiente", activo: atras > 0) { mover(-1) }
                    .opacity(diaElegido == nil ? 1 : 0)
            }
        }
    }

    private func mover(_ d: Int) {
        diaElegido = nil
        atras = max(0, atras + d)
        pedirRecarga()
    }

    private var botonMeses: some View {
        AccesoHeroe(icono: "chart.bar", titulo: "Meses") { PantallaMeses(plataforma: plataforma) }
    }

    private var nombreDelPeriodo: String {
        if let i = diaElegido, let s = series[plataforma], s.puntos.indices.contains(i) {
            return s.nombre(i)
        }
        let anoDeHoy = fechaDeTrabajo.0
        let (ano, mes, dia) = visto.atras > 0 ? Self.partes(visto.desde) : fechaDeTrabajo
        let otroAno = ano != anoDeHoy ? " \(ano)" : ""
        let nombreMes = SerieCobrado.nombreDelMes(mes)
        switch periodoCargado {
        case "dia":
            return visto.atras == 0 ? "Hoy" : visto.atras == 1 ? "Ayer" : SerieCobrado.dia(visto.desde)
        case "semana":
            return visto.atras == 0 ? "Esta semana" : "Semana del \(Fechas.corta(visto.desde))"
        case "quincena":
            
            return (dia <= 15 ? "1.ª quincena" : "2.ª quincena")
                + (mes != fechaDeTrabajo.1 || ano != anoDeHoy ? " \(nombreMes.prefix(3))" : "")
        case "mes": return nombreMes.capitalized + otroAno
        case "ano": return "\(ano)"
        default: return "Desde el principio"
        }
    }

    private static func partes(_ iso: String) -> (Int, Int, Int) {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? (p[0], p[1], p[2]) : (0, 0, 0)
    }

    private var fechaDeTrabajo: (Int, Int, Int) {
        let iso = reservaMes?.jornada ?? prevision?.jornada ?? ""
        let p = iso.split(separator: "-").compactMap { Int($0) }
        if p.count == 3 { return (p[0], p[1], p[2]) }
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return (c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private var lineaDeApoyo: String? {
        let total = cobrados["todo"] ?? 0
        let parte = total > 0 ? Int(((cobrados[plataforma] ?? 0) / total * 100).rounded()) : 0
        switch plataforma {
        case "todo":
            if visto.atras > 0 {
                
                guard periodoCargado == "mes", let p = reservaMes?.pedia[String(visto.desde.prefix(7))], p > 0
                else { return nil }
                return "de \(Formato.eurosRedondos(p)) que pedía la Reserva"
            }
            guard let r = reservaMes, r.objetivoDia > 0 else { return nil }
            switch periodoCargado {
            case "dia": return "de \(Formato.eurosJustos(r.objetivoDia)) que pide la Reserva hoy"
            case "mes": return "de \(Formato.eurosRedondos(r.objetivoMes)) que pide la Reserva este mes"
            case "quincena":
                let dias = fechaDeTrabajo.2 <= 15 ? 15 : max(r.diasMes - 15, 1)
                return "de \(Formato.eurosRedondos(r.objetivoDia * Double(dias))) que pide la Reserva en la quincena"
            case "ano", "total":
                return medias?.alMes.map { "unos \(Formato.eurosRedondos($0)) al mes de media" }
            default: return nil
            }
        case "tienda":
            return total > 0 ? "\(parte) % de todo lo de este periodo" : nil
        default:
            var partes: [String] = []
            if !enDinero {
                partes.append("\(Formato.tokens(tokens, unidad: "tokens"))")
                if horas > 0 { partes.append(Formato.duracion(horas)) }
            }
            if total > 0 { partes.append("\(parte) % del total") }
            return partes.isEmpty ? nil : partes.joined(separator: " · ")
        }
    }

    private func filaDelRitmo(dia: Int, de total: Int) -> some View {
        let cuenta = Text("Día \(dia) de \(total)").foregroundStyle(Marcador.apoyo)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Diseno.hueco1) {
                cuenta
                Spacer(minLength: Diseno.hueco1)
                pastillaDelRitmo
            }
            VStack(alignment: .leading, spacing: Diseno.hueco1) {
                cuenta
                pastillaDelRitmo
            }
        }
        .font(.subheadline.weight(.semibold))
        .monospacedDigit()
        .frame(minHeight: 30)
    }

    @ViewBuilder
    private var pastillaDelRitmo: some View {
        let racha = ((resumenDe(plataforma)?["racha"] as? [String: Any])?["actual"] as? Int) ?? 0
        if plataforma == "todo", periodoCargado == "mes", let r = reservaMes, r.objetivoDia > 0 {
            let delante = r.porDelante >= 0
            PastillaDeCristal(
                texto: delante ? "\(Formato.eurosRedondos(r.porDelante)) por delante del ritmo"
                               : "\(Formato.eurosRedondos(-r.porDelante)) por detrás del ritmo",
                icono: delante ? "gauge.with.dots.needle.67percent" : "gauge.with.dots.needle.33percent",
                tinte: delante ? .green : .orange)
        } else if let t = medias?.tendenciaMes, periodoCargado == "mes" {

            PastillaDeCristal(texto: "\(t.porcentaje) % \(t.sube ? "más" : "menos") al día que \(t.contra)",
                              icono: t.sube ? "arrow.up.right" : "arrow.down.right",
                              tinte: t.sube ? .green : .red)
        } else if racha > 1 {
            PastillaDeCristal(texto: "\(racha) días seguidos", icono: "flame.fill", tinte: .orange)
        }
    }

    private var tinta: TintaDeRelieve {
        TintaDeRelieve(plataforma: plataforma, modo: modo, tema: tema)
    }

    private var version: String { "\(plataforma)-\(periodoCargado)-\(visto.atras)" }

    @ViewBuilder
    private var relieve: some View {
        if let s = series[plataforma], periodoCargado != "dia" {
            RelieveCobrado(serie: s, tinta: tinta, margen: Diseno.margen, eje: ejeDelPeriodo,
                           referencia: referencia, elegido: $diaElegido, rastreando: $rastreando,
                           alSoltar: { soltado = Date() })
                .id(version)
                .transition(.opacity)
        } else {
            
            let deHoy = plataforma == "todo" && periodoCargado == "dia" && visto.atras == 0
            MareaDeHoy(euros: cobrados[plataforma] ?? 0,
                       objetivo: deHoy ? reservaMes?.objetivoDia ?? 0 : 0,
                       escala: periodoCargado == "dia" ? reservaMes?.objetivoDia ?? 0 : 0,
                       falta: reservaMes?.faltaHoy ?? 0, porEncima: reservaMes?.extraHoy ?? 0,
                       tinta: tinta, margen: Diseno.margen,
                       enDirecto: enDirectoAhora && periodoCargado == "dia" && visto.atras == 0
                           && plataforma != "tienda")
                .id(version)
                .transition(.opacity)
        }
    }

    private var referencia: ReferenciaDeRelieve? {
        guard visto.atras == 0, let s = series[plataforma] else { return nil }
        if s.paso == "dia", plataforma == "todo", let r = reservaMes, r.objetivoDia > 0,
           periodoCargado == "mes" || periodoCargado == "quincena" {
            let e = Formato.eurosJustos(r.objetivoDia)
            return ReferenciaDeRelieve(euros: r.objetivoDia, texto: e, voz: "Objetivo del día, \(e)")
        }
        if s.paso == "mes", let m = medias?.alMes, m > 0 {
            let e = Formato.eurosRedondos(m)
            return ReferenciaDeRelieve(euros: m, texto: plataforma == "todo" ? "media" : "media \(e)",
                                       voz: "La media al mes, \(e)")
        }
        return nil
    }

    @ViewBuilder
    private var ejeDeAbajo: some View {
        if let cinta = cintaDelPeriodo {
            CintaDeDias(valores: cinta.valores, hoy: cinta.hoy,
                        color: Diseno.colorDePlataforma(plataforma),
                        enDirecto: enDirectoAhora && cinta.hoy != nil,
                        hoyCubierto: plataforma == "todo" && (prevision?.objetivoCubierto ?? false),
                        resaltada: cinta.resaltada, version: version)
                .padding(.horizontal, Diseno.margen)
        } else {
            let r = rotulos
            if !r.lista.isEmpty {
                RotulosDelEje(rotulos: r.lista, resaltado: r.resaltado)
                    .padding(.horizontal, Diseno.margen)
            }
        }
    }

    private var rotulos: (lista: [RotulosDelEje.Rotulo], resaltado: Int?) {
        guard let s = series[plataforma] else { return ([], nil) }
        func casillas(_ letras: [String]) -> [RotulosDelEje.Rotulo] {
            letras.enumerated().map { .init(texto: $1, x: (CGFloat($0) + 0.5) / CGFloat(letras.count)) }
        }
        switch periodoCargado {
        case "semana" where s.puntos.count <= 7:
            return (casillas(["L", "M", "X", "J", "V", "S", "D"]), diaElegido)
        case "ano" where s.paso == "mes":
            let i = diaElegido.flatMap { s.puntos.indices.contains($0) ? Self.partes(s.puntos[$0].fecha).1 - 1 : nil }
            return (casillas(["E", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]), i)
        case "total":
            
            let n = CGFloat(max(s.puntos.count - 1, 1))
            var lista: [RotulosDelEje.Rotulo] = []
            var anterior = ""
            for (i, p) in s.puntos.enumerated() where p.fecha.prefix(4) != anterior {
                anterior = String(p.fecha.prefix(4))
                let x = CGFloat(i) / n
                if let u = lista.last, x - u.x < 0.14 { lista.removeLast() }
                lista.append(.init(texto: anterior, x: min(x, 0.9), desdeAhi: true))
            }
            return (lista, nil)
        default: return ([], nil)
        }
    }

    private var cintaDelPeriodo: (valores: [Double?], hoy: Int?, resaltada: Int?, dia: Int,
                                  casillaDe: [Int?])? {
        guard periodoCargado == "mes" || periodoCargado == "quincena",
              let s = series[plataforma], s.paso == "dia" else { return nil }
        
        let deAntes = visto.atras > 0
        let hoyDia = deAntes ? Self.partes(visto.hasta).2 : fechaDeTrabajo.2
        let diasMes = deAntes ? hoyDia : reservaMes?.diasMes ?? 31
        let (desde, hasta): (Int, Int) = periodoCargado == "mes" ? (1, diasMes)
            : (hoyDia <= 15 ? (1, 15) : (16, diasMes))
        var valores = [Double?](repeating: nil, count: max(hasta - desde + 1, 1))
        for d in desde...max(desde, min(hoyDia, hasta)) { valores[d - desde] = 0 }
        var indiceDe: [Int: Int] = [:]
        for (i, punto) in s.puntos.enumerated() {
            guard let d = Int(punto.fecha.suffix(2)), d >= desde, d <= hasta else { continue }
            valores[d - desde] = (valores[d - desde] ?? 0) + punto.euros
            indiceDe[i] = d - desde
        }
        let hoy = !deAntes && (desde...hasta).contains(hoyDia) ? hoyDia - desde : nil
        let resaltada = diaElegido.flatMap { indiceDe[$0] }
        return (valores, hoy, resaltada, min(max(hoyDia - desde + 1, 1), valores.count),
                s.puntos.indices.map { indiceDe[$0] })
    }

    private var ejeDelPeriodo: EjeDeDias? {
        guard let s = series[plataforma] else { return nil }
        if let c = cintaDelPeriodo {
            let casillas = c.casillaDe.compactMap { $0 }
            guard casillas.count == c.casillaDe.count, casillas == casillas.sorted(),
                  Set(casillas).count == casillas.count else { return nil }
            return EjeDeDias(casillas: c.valores.count, espacio: CintaDeDias.espacio(c.valores.count),
                             casillaDe: casillas)
        }
        if periodoCargado == "semana", s.puntos.count <= 7 {
            return EjeDeDias(casillas: 7, espacio: 0, casillaDe: Array(s.puntos.indices))
        }
        if periodoCargado == "ano", s.paso == "mes" {
            return EjeDeDias(casillas: 12, espacio: 0, casillaDe: s.puntos.map { Self.partes($0.fecha).1 - 1 })
        }
        return nil
    }
}

@MainActor
final class MemoriaDeInicio {
    static let compartida = MemoriaDeInicio()

    struct Cifras {
        let todas: [String: [String: Any]]
        let orden: [String]
        let cobrados: [String: Double]
        let series: [String: SerieCobrado]
    }

    var cifras: [String: Cifras] = [:]
    var plataformas: [(clave: String, nombre: String, aMano: Bool)] = []
    var prevision: PrevisionHoy?
    var reservaMes: ReservaMes?

    func olvidar() {
        cifras = [:]
        plataformas = []
        prevision = nil
        reservaMes = nil
    }
}
