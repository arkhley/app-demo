import SwiftUI

enum DestinoAjuste: Hashable {
    case cuenta, informacion, seguridad, faceID
    
    case plataforma(String)
    case canal, codigos, videos, borrarPedidos
    case reserva, impuestos, contactos
    case notificaciones, temas, claves, registro
}

enum DestinoDinero: Hashable {
    
    case meses(String)
    case reserva, impuestos, gastosFijos, monedero
}

@MainActor
@Observable
final class Navegador {
    var pestana = "inicio"
    var ajustesAbiertos = false
    var caminoAjustes: [DestinoAjuste] = []
    var caminoDinero: [DestinoDinero] = []

    func abrirAjustes(_ camino: DestinoAjuste...) { abrirAjustes(en: camino) }

    func abrirAjustes(en camino: [DestinoAjuste]) {
        caminoAjustes = camino
        ajustesAbiertos = true
    }

    func abrirDinero(_ d: DestinoDinero) {
        ajustesAbiertos = false
        caminoDinero = [d]
        pestana = "cobros"
    }
}

struct BotonDeAjustes: View {
    @Environment(Navegador.self) private var navegador

    var body: some View {
        Button { navegador.abrirAjustes() } label: {
            Avatar(lado: 40)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.mini)
        .chocable(.circulo, reacciona: true)
        .llegaComoElIPhone()
        .accessibilityLabel("Ajustes")
    }
}

struct AvatarEnLaBarra: ToolbarContent {
    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) { BotonDeAjustes() }
            .sharedBackgroundVisibility(.hidden)
    }
}
