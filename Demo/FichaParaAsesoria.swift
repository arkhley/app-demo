import PhotosUI
import SwiftUI

struct CasillaAsesoria: Identifiable, Equatable {
    let nombre: String
    let texto: String
    
    let copiar: Bool
    var id: String { nombre }

    static func lista(_ j: Any?) -> [CasillaAsesoria] {
        (j as? [[String: Any]] ?? []).compactMap { c in
            guard let nombre = c["nombre"] as? String, let texto = c["texto"] as? String else { return nil }
            return CasillaAsesoria(nombre: nombre, texto: texto, copiar: c["copiar"] as? Bool ?? true)
        }
    }
}

struct CasillasParaCopiar: View {
    let casillas: [CasillaAsesoria]
    @Binding var copiadas: Set<String>

    private var total: Int { casillas.count(where: \.copiar) }

    var body: some View {
        Section {
            ForEach(casillas) { c in
                if c.copiar {
                    Button { copiar(c) } label: { fila(c) }
                        .tint(Color.primary)
                        .accessibilityLabel("\(c.nombre): \(c.texto)")
                        .accessibilityValue(copiadas.contains(c.id) ? "Copiado" : "")
                        .accessibilityHint("Lo copia")
                } else {
                    fila(c).accessibilityElement(children: .combine)
                }
            }
        } header: {
            HStack {
                Text("Toca para copiar")
                Spacer()
                Text("\(copiadas.count) de \(total)")
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(copiadas.count)))
            }
        }
        .sensoryFeedback(.success, trigger: copiadas) { antes, ahora in ahora.count > antes.count }
    }

    private func fila(_ c: CasillaAsesoria) -> some View {
        let hecho = copiadas.contains(c.id)
        return HStack(spacing: Diseno.hueco2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(c.nombre).font(.footnote).foregroundStyle(.apoyo)
                Text(c.texto)
                    .font(.body.weight(c.copiar ? .semibold : .regular))
                    .foregroundStyle(Color.primary)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if c.copiar {
                Image(systemName: hecho ? "checkmark.circle.fill" : "doc.on.doc")
                    .foregroundStyle(hecho ? AnyShapeStyle(Diseno.verde) : AnyShapeStyle(.apoyo))
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    private func copiar(_ c: CasillaAsesoria) {
        #if canImport(UIKit)
        UIPasteboard.general.string = c.texto
        #endif
        withAnimation(.smooth(duration: 0.25)) { _ = copiadas.insert(c.id) }
    }
}

struct FacturaParaAdjuntar: View {
    let documento: Data?
    let nombre: String
    
    let poner: (Data?) async -> Void

    @State private var archivo: URL?
    @State private var foto: PhotosPickerItem?
    @State private var subiendo = false

    var body: some View {
        Section("Factura") {
            if let archivo {
                ShareLink(item: archivo) {
                    Label("Guardar la factura para adjuntarla", systemImage: "square.and.arrow.down")
                }
            } else if documento == nil {
                PhotosPicker(selection: $foto, matching: .images) {
                    HStack {
                        Label("Añadir la foto de la factura", systemImage: "photo")
                        if subiendo { Spacer(); ProgressView() }
                    }
                }
                .disabled(subiendo)
            }
        }
        .task(id: documento) { escribir() }
        .onChange(of: foto) { _, nueva in
            guard let nueva else { return }
            foto = nil
            Task {
                subiendo = true
                await poner(try? await nueva.loadTransferable(type: Data.self))
                subiendo = false
            }
        }
    }

    private func escribir() {
        guard let documento else { archivo = nil; return }
        let pdf = documento.starts(with: Data("%PDF-".utf8))
        let limpio = nombre.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Factura-\(limpio.isEmpty ? "gasto" : String(limpio.prefix(40))).\(pdf ? "pdf" : "jpg")")
        do {
            try documento.write(to: url, options: .atomic)
            archivo = url
        } catch { archivo = nil }
    }
}
