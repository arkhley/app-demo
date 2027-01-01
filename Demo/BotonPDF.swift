import SwiftUI

struct BotonPDF: View {
    @Environment(Sesion.self) private var sesion
    let ruta: String
    let nombre: String
    var titulo: String = "Comprobante"

    @State private var archivo: URL?
    @State private var bajando = false
    @State private var fallo: String?

    var body: some View {
        Group {
            if let archivo {
                ShareLink(item: archivo) {
                    etiqueta("square.and.arrow.up", "Compartir \(titulo.lowercased())")
                }
            } else {
                Button { Task { await bajar() } } label: {
                    etiqueta(bajando ? "arrow.down.circle" : "doc.richtext", titulo)
                }
                .disabled(bajando)
            }
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .alert("No se ha podido", isPresented: .init(
            get: { fallo != nil }, set: { if !$0 { fallo = nil } }
        )) {
            Button("Vale", role: .cancel) {}
        } message: {
            Text(fallo ?? "")
        }
    }

    private func etiqueta(_ icono: String, _ texto: String) -> some View {
        HStack {
            if bajando { ProgressView().controlSize(.small) }
            else { Image(systemName: icono) }
            Text(texto)
            Spacer()
        }
        .padding(.vertical, 4)
    }

    private func bajar() async {
        bajando = true
        do {
            archivo = try await API.bajarPDF(ruta, nombre: nombre, testigo: sesion.testigo)
        } catch {
            fallo = error.localizedDescription
        }
        bajando = false
    }
}
