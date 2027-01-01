import SwiftUI

struct PantallaAjustesP1: View {
    @Environment(Sesion.self) private var sesion

    var abrirEditando = false
    
    var alGuardar: (() async -> Void)?

    @State private var campos: [String: String] = [:]
    @State private var guardando = false
    @State private var aviso: (texto: String, bien: Bool)?
    @State private var avisoHistorico: (texto: String, bien: Bool)?
    @State private var estado: Carga<Bool> = .cargando
    
    @State private var editando = false
    
    @State private var camposOriginales: [String: String] = [:]
    @State private var origCiclo = "quincena"
    @State private var origMinimo = ""
    @State private var ciclo = "quincena"
    @State private var minimoCobro = ""

    @State private var cambioMonedero = ""
    @State private var origCambioMonedero = ""
    
    @State private var cambioEstimado = true
    
    @State private var ultimoMonedero: (fecha: String, cambio: Double)?
    
    @State private var porApuntar: (fecha: String, dolares: Double)?
    
    @State private var yaAbierto = false

    private let orden: [(leer: String, guardar: String)] = [
        ("usd_por_token", "por_token"),
        ("comision_plataforma", "comision_plataforma"),
        ("comision_adelanto", "comision_adelanto"),
        ("comision_recibir", "comision_recibir"),
        ("comision_monedero", "comision_monedero"),
        ("club_tokens", "club"),
        ("encargo_tokens_min", "encargo_min"),
        ("encargo_premium_tokens_min", "encargo_premium_min"),
        ("observa_tokens_min", "observa_min"),
    ]

    private var pieCostes: String {
        func n(_ k: String) -> Double {
            Double((campos[k] ?? "").replacingOccurrences(of: ",", with: ".")) ?? 0
        }
        func d(_ x: Double) -> String {
            String(format: "%.2f $", x).replacingOccurrences(of: ".", with: ",")
        }
        let cobro = n("comision_plataforma") + n("comision_recibir") + n("comision_monedero")
        return "Cada cobro cuesta \(d(cobro)) en total; adelantado, \(d(cobro + n("comision_adelanto")))."
    }

    var body: some View {
        List {
            switch estado {
            case .cargando: FilaDeEstado(error: nil)
            case .error(let qué): FilaDeEstado(error: qué)
            default:
                if let aviso { FilaDeBanda(aviso: aviso) }

                Section {
                    FilaDeCampo(titulo: "Euros por dólar", valor: $cambioMonedero, vacio: "0,85",
                                editando: editando, enfocarAlAbrir: abrirEditando)
                    dato("Comisión al recibir", "comision_recibir", "$")
                    dato("Comisión al banco", "comision_monedero", "$")
                } header: {
                    Text("Monedero")
                } footer: {
                    
                    Text(pieCambio)
                }

                Section {
                    dato("Dólares por token", "usd_por_token", "$")
                    dato("Comisión por cobro", "comision_plataforma", "$")
                    dato("Extra por adelantar", "comision_adelanto", "$")
                } header: {
                    Text("Plataforma 1")
                } footer: {
                    Text(pieCostes)
                }

                CuandoTePagan(ciclo: $ciclo, minimo: $minimoCobro, editando: editando)

                Section("Encargos y club") {
                    dato("Club", "club_tokens", "tokens al mes")
                    dato("Encargo normal", "encargo_tokens_min", "tokens/min")
                    dato("Encargo premium", "encargo_premium_tokens_min", "tokens/min")
                    dato("Observar", "observa_tokens_min", "tokens/min")
                }

                Section("Datos de antes") {

                    ImportarPlataforma1 { await cargar() }
                        .padding(.vertical, 6)

                    FilaDeCampo(titulo: "Seguidores que ya tenías", valor: campo("seguidores"),
                                teclado: .numberPad, editando: editando)
                    if let avisoHistorico, !avisoHistorico.bien { Banda(avisoHistorico) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listaConTema()
        .navigationTitle("Plataforma 1")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                
                BotonEditar(editando: $editando, hayCambios: hayCambios,
                            trabajando: guardando) { pulsarBoton() }
            }
        }
        .salidaDelTeclado()
        .animation(Diseno.suave, value: aviso?.texto)
        .animation(Diseno.suave, value: avisoHistorico?.texto)
        .task { await cargar() }
    }

    private func campo(_ clave: String) -> Binding<String> {
        Binding(get: { campos[clave] ?? "" }, set: { campos[clave] = $0 })
    }

    private func dato(_ titulo: String, _ clave: String, _ unidad: String) -> some View {
        FilaDeCampo(titulo: titulo, valor: campo(clave), unidad: unidad, editando: editando)
    }

    private var hayCambios: Bool {
        campos != camposOriginales || ciclo != origCiclo
            || minimoCobro != origMinimo || cambioMonedero != origCambioMonedero
    }

    private var pieCambio: String {
        if let p = porApuntar {
            
            let dolares = Formato.euros(p.dolares).replacingOccurrences(of: "€", with: "$")
            return "Pon el de Monedero para los \(dolares) que te llegaron el \(Formato.diaCorto(p.fecha))"
        }
        if !cambioEstimado { return "El que te ha dado Monedero hoy" }
        guard let u = ultimoMonedero else {
            return "Estimado para hoy · aún no has puesto ninguno de Monedero"
        }
        let valor = String(format: "%.4f", u.cambio).replacingOccurrences(of: ".", with: ",")
        return "Estimado para hoy · el último de Monedero fue \(valor) el \(Formato.diaCorto(u.fecha))"
    }

    private func pulsarBoton() {
        if !editando {
            editando = true
            return
        }
        guard hayCambios else {
            editando = false
            return
        }
        Task {
            await guardar()
            await guardarHistorico()
            if (aviso?.bien ?? true) && (avisoHistorico?.bien ?? true) { editando = false }
        }
    }

    private func cargar() async {
        do {
            let j = try await API.pedir("api/plataforma1/ajustes", testigo: sesion.testigo)
            if let h = j["historico"] as? [String: Any] {

                let tk = h["tokens"] as? Int ?? 0
                campos["hist_tokens"] = tk > 0 ? String(tk) : ""
                campos["hist_desde"] = h["desde"] as? String ?? ""
                let e = h["euros"] as? Double ?? 0
                campos["hist_euros"] = e > 0 ? String(e) : ""
                let ho = h["horas"] as? Double ?? 0
                campos["hist_horas"] = ho > 0 ? String(ho) : ""
                let sg = h["seguidores"] as? Int ?? 0
                campos["seguidores"] = sg > 0 ? String(sg) : ""
            }
            let c = (j["config"] as? [String: Any]) ?? [:]
            if let p = j["cambio_por_apuntar"] as? [String: Any],
               let f = p["fecha"] as? String, let v = p["llega_usd"] as? Double {
                porApuntar = (f, v)
            } else {
                porApuntar = nil
            }
            for ajuste in orden {
                campos[ajuste.leer] = Formato.ajuste(c[ajuste.leer])
            }
            ciclo = c["ciclo"] as? String ?? "quincena"
            minimoCobro = Formato.ajuste(c["minimo_cobro"])
            cambioMonedero = Formato.ajuste(c["eur_por_usd"])
            cambioEstimado = c["cambio_estimado"] as? Bool ?? true
            if let u = c["cambio_monedero_ultimo"] as? [String: Any],
               let f = u["fecha"] as? String, let v = u["cambio"] as? Double {
                ultimoMonedero = (f, v)
            } else {
                ultimoMonedero = nil
            }
            camposOriginales = campos
            origCiclo = ciclo; origMinimo = minimoCobro; origCambioMonedero = cambioMonedero
            if abrirEditando && !yaAbierto { editando = true }
            yaAbierto = true
            estado = .listo(true)
        } catch {
            estado.fallar(error)
        }
    }

    private func guardarHistorico() async {
        bajarTeclado()
        guardando = true
        do {
            let j = try await API.pedir("api/historico/plataforma1", metodo: "POST",
                                        cuerpo: ["tokens": campos["hist_tokens"] ?? "",
                                                 "euros": campos["hist_euros"] ?? "",
                                                 "desde": campos["hist_desde"] ?? "",
                                                 "horas": campos["hist_horas"] ?? ""],
                                        testigo: sesion.testigo)
            let ok = j["ok"] as? Bool ?? false
            avisoHistorico = (j["mensaje"] as? String ?? "Guardado.", ok)
            
            if ok { await cargar() }
        } catch {
            avisoHistorico = (error.localizedDescription, false)
        }
        guardando = false
    }

    private func guardar() async {
        bajarTeclado()
        guardando = true
        aviso = nil

        var cuerpo: [String: any Sendable] = ["ciclo": ciclo,
                                              "minimo": minimoCobro,
                                              "seguidores": campos["seguidores"] ?? ""]
        for ajuste in orden {
            cuerpo[ajuste.guardar] = campos[ajuste.leer] ?? ""
        }
        
        if cambioMonedero != origCambioMonedero && !cambioMonedero.isEmpty {
            cuerpo["cambio_monedero"] = cambioMonedero
        }
        do {
            let j = try await API.pedir("api/plataforma1/ajustes", metodo: "POST",
                                        cuerpo: cuerpo, testigo: sesion.testigo)
            let ok = j["ok"] as? Bool ?? false
            aviso = (j["mensaje"] as? String ?? "Guardado.", ok)
            
            if ok {
                await cargar()
                await alGuardar?()
            }
        } catch {
            aviso = (error.localizedDescription, false)
        }
        guardando = false
    }
}

struct CuandoTePagan: View {
    @Binding var ciclo: String
    @Binding var minimo: String
    let editando: Bool

    var body: some View {
        Section {
            if editando {
                Picker("Cada cuánto", selection: $ciclo) {
                    ForEach(Ciclos.todos, id: \.clave) { c in Text(c.nombre).tag(c.clave) }
                }
                .pickerStyle(.menu)
            } else {
                LabeledContent("Cada cuánto") {
                    Text(Ciclos.nombre(ciclo)).foregroundStyle(.primary)
                }
            }
            if ciclo != "manual" {
                
                FilaDeCampo(titulo: "Mínimo para transferir", valor: $minimo, unidad: "$",
                            editando: editando)
            }
        } header: {
            Text("Cuándo te pagan")
        } footer: {
            if ciclo != "manual" {
                Text("Si no se llega, no hay transferencia ni comisión: se junta con el periodo siguiente.")
            }
        }
    }
}
