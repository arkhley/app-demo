import SwiftUI

struct PantallaAjustesTienda: View {
    @Environment(Sesion.self) private var sesion

    @State private var activo = true
    @State private var confirmados = 0
    @State private var estado: Carga<Bool> = .cargando
    @State private var cargado = false
    @State private var aviso: (texto: String, bien: Bool)?
    @State private var suscriptores: Int?

    @State private var activoLeido: Bool?

    var body: some View {
        List {
            switch estado {
            case .cargando: FilaDeEstado(error: nil)
            case .error(let qué): FilaDeEstado(error: qué)
            default:
                if let aviso { FilaDeBanda(aviso: aviso) }
                Section {
                    Toggle("Comprobar los pagos en tokens", isOn: $activo)
                    if confirmados > 0 {
                        LabeledContent("Cobros confirmados solos", value: Formato.numero(confirmados))
                    }
                } footer: {

                    Text("Confirma el cobro cuando llega la propina por Plataforma 1. Aprobar el pedido sigue siendo cosa tuya.")
                }

                Section {
                    enlace("megaphone.fill", .orange, "Canal",
                           suscriptores.map { "\(Formato.numero($0)) suscriptores" } ?? "") { PantallaCanal() }
                    
                    enlace("ticket.fill", .pink, "Códigos") { PantallaCodigos() }
                    enlace("film.fill", .indigo, "Vídeos") { PantallaVideos() }
                }

                Section {
                    enlace("trash.fill", .red, "Borrar pedidos") { PantallaBorrarHistorial() }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listaConTema()
        .navigationTitle("Tienda")
        .navigationBarTitleDisplayMode(.inline)

        .onChange(of: activo) { _, nuevo in
            guard cargado, nuevo != activoLeido else { return }
            Task { await guardar(nuevo) }
        }
        .task { await cargar() }
    }

    private func enlace<Destino: View>(_ icono: String, _ color: Color, _ titulo: String,
                                       _ valor: String = "",
                                       @ViewBuilder destino: () -> Destino) -> some View {
        NavigationLink(destination: destino()) {
            EtiquetaDeAjuste(icono: icono, color: color, titulo: titulo, valor: valor)
        }
    }

    private func cargar() async {
        do {
            let j = try await API.pedir("api/inicio?plataforma=tienda&periodo=mes",
                                        testigo: sesion.testigo)
            let t = (j["tienda"] as? [String: Any]) ?? [:]
            let c = (t["cobros_auto"] as? [String: Any]) ?? [:]
            activo = c["activo"] as? Bool ?? true
            activoLeido = activo
            confirmados = c["confirmados"] as? Int ?? 0
            estado = .listo(true)
            cargado = true
            if let c = try? await API.pedir("api/canal", testigo: sesion.testigo) {
                suscriptores = c["suscriptores"] as? Int
            }
        } catch {
            estado.fallar(error)
        }
    }

    private func guardar(_ nuevo: Bool) async {
        do {
            _ = try await API.pedir("api/canal/accion", metodo: "POST",
                                    cuerpo: ["accion": "cobros_auto", "activo": nuevo],
                                    testigo: sesion.testigo)
            activoLeido = nuevo
            aviso = (nuevo ? "Comprobación encendida." : "Comprobación apagada.", true)
        } catch {
            aviso = (error.localizedDescription, false)
            activo = !nuevo        
        }
    }
}
