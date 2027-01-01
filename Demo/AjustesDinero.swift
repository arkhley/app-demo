import SwiftUI

struct PantallaAjustesReserva: View {
    @Environment(Sesion.self) private var sesion

    @State private var objetivo: Double = 0
    @State private var supone: PantallaHucha.Supone?
    @State private var textoObjetivo = ""
    @State private var textoAhorro = ""
    @State private var textoSaldo = ""

    @State private var original: [String] = []
    @State private var estado: Carga<Bool> = .cargando
    @State private var editando = false
    @State private var trabajando = false
    @State private var aviso: (texto: String, bien: Bool)?

    private var escrito: Double? {
        Double(textoObjetivo.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    private var hayCambios: Bool { [textoObjetivo, textoAhorro, textoSaldo] != original }

    var body: some View {
        List {
            switch estado {
            case .cargando: FilaDeEstado(error: nil)
            case .error(let qué): FilaDeEstado(error: qué)
            default:
                if let aviso { FilaDeBanda(aviso: aviso) }
                Section {
                    FilaDeCampo(titulo: "Al día", valor: $textoObjetivo, unidad: "€", editando: editando)
                    if let o = escrito, o > 0 { equivalencias(o) }
                } header: {
                    Text("Objetivo")
                } footer: {
                    Text("Todas las plataformas juntas, Tienda y Pasarela incluidos.")
                }
                Section("Ahorro") {
                    FilaDeCampo(titulo: "De cada ganancia", valor: $textoAhorro, unidad: "%",
                                editando: editando)
                }
                Section {
                    FilaDeCampo(titulo: "Saldo", valor: $textoSaldo, unidad: "€",
                                teclado: .numbersAndPunctuation, editando: editando)
                } footer: {
                    
                    Text("Cámbialo solo para empezar con lo que ya tengas. Vacío, vuelve al calculado.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .listaConTema()
        .navigationTitle("Reserva")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                BotonEditar(editando: $editando, hayCambios: hayCambios, trabajando: trabajando) {
                    Task { await guardar() }
                }
            }
        }
        .salidaDelTeclado()
        .animation(Diseno.suave, value: aviso?.texto)
        .task { await cargar() }
    }

    @ViewBuilder
    private func equivalencias(_ o: Double) -> some View {
        let igual = abs(o - objetivo) < 0.001
        let dias = (supone?.diasDelMes ?? 0) > 0 ? supone!.diasDelMes : 30
        let semana = igual ? (supone?.alaSemana ?? o * 7) : o * 7
        let alMes = igual ? (supone?.alMes ?? o * Double(dias)) : o * Double(dias)
        let porEuro: Double? = {
            guard let td = supone?.tokensDia, objetivo > 0 else { return nil }
            return Double(td) / objetivo
        }()
        fila("A la semana", Formato.euros(semana))
        fila("Al mes (\(dias) días)", Formato.euros(alMes))
        if let t = porEuro {
            fila("Tokens al día", Formato.tokens(
                igual ? (supone?.tokensDia ?? Int((o * t).rounded())) : Int((o * t).rounded()), unidad: ""))
            fila("Tokens al mes", Formato.tokens(
                igual ? (supone?.tokensMes ?? Int((o * t * Double(dias)).rounded()))
                      : Int((o * t * Double(dias)).rounded()), unidad: ""))
        }
    }

    private func fila(_ titulo: String, _ valor: String) -> some View {
        LabeledContent(titulo) {
            Text(valor).monospacedDigit().foregroundStyle(.apoyo).contentTransition(.numericText())
        }
    }

    private func cargar() async {
        do {
            let j = try await API.pedir("api/hucha", testigo: sesion.testigo)
            
            guard !editando else { return }
            objetivo = (j["objetivo"] as? NSNumber)?.doubleValue ?? 0
            if let sp = j["supone"] as? [String: Any] {
                supone = PantallaHucha.Supone(
                    alaSemana: (sp["a_la_semana"] as? NSNumber)?.doubleValue ?? 0,
                    alMes: (sp["al_mes"] as? NSNumber)?.doubleValue ?? 0,
                    diasDelMes: sp["dias_del_mes"] as? Int ?? 0,
                    tokensDia: sp["tokens_dia"] as? Int, tokensMes: sp["tokens_mes"] as? Int)
            } else { supone = nil }
            textoObjetivo = Formato.ajuste(objetivo)
            textoAhorro = Formato.ajuste((j["ahorro_porcentaje"] as? NSNumber)?.doubleValue ?? 0)
            textoSaldo = Formato.ajuste((j["saldo"] as? NSNumber)?.doubleValue ?? 0)
            original = [textoObjetivo, textoAhorro, textoSaldo]
            estado = .listo(true)
        } catch {
            estado.fallar(error)
        }
    }

    private func guardar() async {
        bajarTeclado()
        trabajando = true
        defer { trabajando = false }
        do {
            if original.count == 3, [textoObjetivo, textoAhorro] != Array(original.prefix(2)) {
                guard try await mandar(["accion": "ajustes", "objetivo": textoObjetivo,
                                        "ahorro": textoAhorro]) else { return }
            }
            if original.count == 3, textoSaldo != original[2] {
                guard try await mandar(["accion": "saldo", "saldo": textoSaldo]) else { return }
            }
            editando = false
            await cargar()
        } catch {
            aviso = (error.localizedDescription, false)
        }
    }

    private func mandar(_ cuerpo: [String: any Sendable]) async throws -> Bool {
        let r = try await API.pedir("api/hucha/ajustes", metodo: "POST", cuerpo: cuerpo,
                                    testigo: sesion.testigo)
        let bien = r["ok"] as? Bool ?? true
        aviso = (r["mensaje"] as? String ?? "Guardado.", bien)
        return bien
    }
}

struct PantallaAjustesImpuestos: View {
    @Environment(Sesion.self) private var sesion

    private struct Campos: Equatable {
        var desde = ""
        var dificil = ""
        var deduccion = 0
        var compensar = ""
        var comisiones = false
    }

    @State private var info: DatosImpuestos.InfoCuota?
    @State private var alta = ""
    @State private var c = Campos()
    @State private var leido = Campos()
    @State private var cuota = ""
    @State private var cuotaAntes = ""
    @State private var cuotaDesde = ""
    @State private var usarCalculada = false
    @State private var hayClave: Bool?
    @State private var correoAsesoria = ""
    @State private var hojaAsesoria = false
    @State private var hojaClave = false
    @State private var estado: Carga<Bool> = .cargando
    @State private var editando = false
    @State private var trabajando = false
    @State private var aviso: (texto: String, bien: Bool)?

    private var hayCambios: Bool { c != leido || cuotaCambiada || usarCalculada }

    var body: some View {
        List {
            switch estado {
            case .cargando: FilaDeEstado(error: nil)
            case .error(let qué): FilaDeEstado(error: qué)
            default:
                if let aviso { FilaDeBanda(aviso: aviso) }
                if let info { autonomo(info) }

                Section("Gastos automáticos") {
                    FilaDeCampo(titulo: "Difícil justificación", valor: $c.dificil, unidad: "%",
                                editando: editando)
                    Toggle("Comisiones de Plataforma 1 y Monedero", isOn: $c.comisiones).disabled(!editando)
                }

                Section {
                    if editando {
                        Picker("Deducción del 130 en \(String(anioAlta))", selection: $c.deduccion) {
                            ForEach([100, 75, 50, 25, 0], id: \.self) { v in Text(deducir(v)).tag(v) }
                        }
                    } else {
                        LabeledContent("Deducción del 130 en \(String(anioAlta))") {
                            Text(deducir(c.deduccion)).foregroundStyle(.primary)
                        }
                    }
                    FilaDeCampo(titulo: "IVA a compensar de antes", valor: $c.compensar, unidad: "€",
                                editando: editando)
                } header: {
                    Text("Modelos 130 y 303")
                } footer: {
                    Text("La de \(String(anioAlta)) sale del «Deducciones» del 130 de tu gestoría. Desde \(String(anioAlta + 1)) la calcula la app con lo ganado el año anterior.")
                }

                Section("Gestoría") {
                    Button { hojaAsesoria = true } label: {
                        filaQueAbre("Cuenta de la gestoría", correoAsesoria.isEmpty ? "Sin poner" : correoAsesoria)
                    }
                    NavigationLink("Clientes y proveedores", value: DestinoAjuste.contactos)
                }

                Section("Declarar gastos") {
                    Button { hojaClave = true } label: {
                        filaQueAbre("Clave del lector", hayClave.map { $0 ? "Puesta" : "Sin poner" } ?? "")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listaConTema()
        .navigationTitle("Impuestos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                BotonEditar(editando: $editando, hayCambios: hayCambios, trabajando: trabajando) {
                    Task { await guardar() }
                }
            }
        }
        .salidaDelTeclado()
        .sheet(isPresented: $hojaAsesoria, onDismiss: leerCuenta) { HojaCuentaAsesoria() }
        .sheet(isPresented: $hojaClave) { HojaClaveDeClaude { hayClave = true } }
        .animation(Diseno.suave, value: aviso?.texto)
        .task { await cargar() }
    }

    private func filaQueAbre(_ titulo: String, _ valor: String) -> some View {
        LabeledContent {
            Text(valor).foregroundStyle(.apoyo).lineLimit(1).truncationMode(.middle)
        } label: {
            Text(titulo).foregroundStyle(Color.primary)
        }
        .contentShape(.rect)
    }

    private func deducir(_ v: Int) -> String { v == 0 ? "Ninguna" : "\(v) € al trimestre" }

    @ViewBuilder
    private func autonomo(_ info: DatosImpuestos.InfoCuota) -> some View {
        Section {
            FilaDeCampo(titulo: "Cuota al mes", valor: $cuota, unidad: "€", editando: editando)
            if cuotaCambiada {
                Picker("Desde", selection: $cuotaDesde) {
                    ForEach(mesesDeCuota(info), id: \.self) { m in
                        Text(CobrosHucha.nombreDelMes(m, conAño: true)).tag(m)
                    }
                }
            }
            if editando, info.origen == "a_mano", let k = info.calculada, !usarCalculada {
                Button("Usar la calculada · \(Formato.euros(k.euros))") {
                    usarCalculada = true
                    cuota = Formato.ajuste(k.euros)
                    cuotaAntes = cuota
                }
            }
            FilaDeCampo(titulo: "De alta desde", valor: $c.desde, teclado: .numbersAndPunctuation,
                        vacio: "AAAA-MM", editando: editando)
        } header: {
            Text("Autónomo")
        } footer: {

            let pie = pieCuota(info)
            if !pie.isEmpty { Text(pie) }
        }
    }

    private var anioAlta: Int { Int(alta.prefix(4)) ?? 2026 }

    private var cuotaCambiada: Bool {
        !usarCalculada && cuota.trimmingCharacters(in: .whitespaces) != cuotaAntes
    }

    private func mesesDeCuota(_ info: DatosImpuestos.InfoCuota) -> [String] {
        guard info.mes.count == 7, let a = Int(info.mes.prefix(4)),
              let m = Int(info.mes.suffix(2)) else { return [info.mes] }
        let lista = (1...(m + 1))
            .map { $0 == 13 ? "\(a + 1)-01" : String(format: "%04d-%02d", a, $0) }
            .filter { $0 >= alta }
        return lista.isEmpty ? [info.mes] : lista
    }

    private func pieCuota(_ info: DatosImpuestos.InfoCuota) -> String {
        let mes = { (m: String) in CobrosHucha.nombreDelMes(m, conAño: true) }
        var partes: [String] = []
        if cuotaCambiada {
            partes.append("Vale desde \(mes(cuotaDesde)) hasta diciembre.")
        } else if usarCalculada, let k = info.calculada {
            partes.append("Todo \(String(k.anio)) con la calculada.")
        } else {
            switch info.origen {
            case "tarifa_plana":
                partes.append("Tarifa plana hasta \(mes(info.tarifaPlanaHasta)).")
            case "calculada":
                if let k = info.calculada {
                    partes.append("Calculada con lo que ganaste en \(String(k.anio - 1)) (\(Formato.euros(k.rendimiento)) al mes de rendimiento): \(k.nombre).")
                }
            default:
                if !info.desde.isEmpty {
                    var t = "La tuya desde \(mes(info.desde))."
                    if let k = info.calculada { t += " La calculada es \(Formato.euros(k.euros))." }
                    partes.append(t)
                }
            }
        }
        if let r = info.ritmo {
            partes.append(r.euros > info.euros
                ? "Con lo que llevas de \(String(r.anio)) te toca el \(r.nombre) (\(Formato.euros(r.euros))): si sigue así, al regularizar te pedirán unos \(Formato.euros(r.diferencia))."
                : "Con lo que llevas de \(String(r.anio)) te toca el \(r.nombre) (\(Formato.euros(r.euros))).")
        }
        if let s = info.siguiente {
            partes.append("En \(String(s.anio)), unos \(Formato.euros(s.euros)) al mes (\(s.nombre)), con lo que llevas de \(String(s.anio - 1)).")
        }
        if let t = [info.calculada, info.siguiente].compactMap({ $0 }).first(where: { $0.tablaVieja }) {
            partes.append("Con la tabla de \(String(t.anioTabla)): la de \(String(t.anio)) aún no ha salido.")
        }
        return partes.joined(separator: " ")
    }

    private func leerCuenta() {
        #if !MAQUETA
        correoAsesoria = CuentaAsesoria.leer()?.correo ?? ""
        #endif
    }

    private func cargar() async {
        leerCuenta()
        do {
            let j = try await API.pedir("api/impuestos", testigo: sesion.testigo)
            guard !editando else { return }
            let d = DatosImpuestos(j)
            alta = d.ajustes["autonomo_desde"] as? String ?? ""
            info = d.cuotaAutonomo
            cuota = Formato.ajuste(d.cuotaAutonomo.euros)
            cuotaAntes = cuota
            cuotaDesde = d.cuotaAutonomo.mes
            usarCalculada = false
            c = Campos(desde: alta,
                       dificil: Formato.ajuste(d.ajustes["dificil_justificacion_pct"]),
                       deduccion: Int((d.ajustes["deduccion_trimestral"] as? NSNumber)?.doubleValue ?? 0),
                       compensar: Formato.ajuste(d.ajustes["iva_a_compensar_inicial"]),
                       comisiones: d.ajustes["comisiones_como_gasto"] as? Bool ?? false)
            leido = c
            estado = .listo(true)
        } catch {
            estado.fallar(error)
        }
        if let j = try? await API.pedir("api/impuestos/gasto/clave", testigo: sesion.testigo) {
            hayClave = j["hay"] as? Bool ?? false
        }
    }

    private func guardar() async {
        bajarTeclado()
        trabajando = true
        defer { trabajando = false }
        do {
            var cuerpo: [String: any Sendable] = ["autonomo_desde": c.desde,
                                                  "dificil_justificacion_pct": c.dificil,
                                                  "deduccion_trimestral": c.deduccion,
                                                  "iva_a_compensar_inicial": c.compensar,
                                                  "comisiones_como_gasto": c.comisiones]

            if usarCalculada {
                cuerpo["usar_calculada"] = true
            } else if cuotaCambiada {
                cuerpo["cuota_autonomo"] = cuota
                cuerpo["cuota_desde"] = cuotaDesde
            }
            _ = try await API.pedir("api/impuestos/ajustes", metodo: "POST", cuerpo: cuerpo,
                                    testigo: sesion.testigo)
            aviso = ("Guardado.", true)
            editando = false
            await cargar()
        } catch {
            aviso = (error.localizedDescription, false)
        }
    }
}

struct HojaClaveDeClaude: View {
    let alGuardar: () -> Void

    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    @State private var clave = ""
    @State private var trabajando = false
    @State private var aviso: String?

    var body: some View {
        NavigationStack {
            Form {
                if let aviso { Text(aviso).font(.footnote).foregroundStyle(Diseno.rojo) }
                Section {
                    SecureField("Clave nueva", text: $clave)
                    if let url = URL(string: "https://example.com") {
                        Link("Crear la clave", destination: url)
                    }
                } footer: {
                    Text("Se guarda en tu servidor. La nueva sustituye a la que haya.")
                }
            }
            .navigationTitle("Clave del lector")
            .navigationBarTitleDisplayMode(.inline)
            .salidaDelTeclado()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { cerrar() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await guardar() } } label: { MarcaConfirmar(trabajando: trabajando) }
                        .disabled(trabajando || clave.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func guardar() async {
        trabajando = true
        defer { trabajando = false }
        do {
            _ = try await API.pedir("api/impuestos/gasto/clave", metodo: "POST",
                                    cuerpo: ["clave": clave.trimmingCharacters(in: .whitespacesAndNewlines)],
                                    testigo: sesion.testigo)
            alGuardar()
            cerrar()
        } catch {
            aviso = error.localizedDescription
        }
    }
}
