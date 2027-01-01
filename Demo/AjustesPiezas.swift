import SwiftUI

struct EtiquetaDeAjuste: View {
    var icono: String?
    var color: Color = .gray
    let titulo: String
    var valor: String = ""
    
    var detalle: String = ""

    var body: some View {
        LabeledContent {
            if !valor.isEmpty {
                Text(valor).foregroundStyle(.apoyo).monospacedDigit()
            }
        } label: {
            HStack(spacing: Diseno.hueco2) {
                if let icono { FichaIcono(simbolo: icono, color: color) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(titulo).foregroundStyle(.primary)
                    if !detalle.isEmpty { Text(detalle).font(.footnote).foregroundStyle(.apoyo) }
                }
            }
        }
    }
}

struct FilaDeCampo: View {
    let titulo: String
    @Binding var valor: String
    var unidad: String = ""
    var teclado: UIKeyboardType = .decimalPad
    
    var vacio: String = "0"
    let editando: Bool
    var enfocarAlAbrir = false
    @FocusState private var enfocado: Bool

    var body: some View {
        LabeledContent {
            HStack(spacing: 4) {
                if editando {
                    TextField(vacio, text: $valor)
                        .keyboardType(teclado)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .multilineTextAlignment(.trailing)
                        .focused($enfocado)
                        .frame(minWidth: 70)
                } else {
                    Text(valor.isEmpty ? vacio : valor)
                }
                if !unidad.isEmpty { Text(unidad) }
            }
            .monospacedDigit()
            .foregroundStyle(.primary)
        } label: {
            Text(titulo)
        }
        
        .contentShape(.rect)
        .onTapGesture { if editando { enfocado = true } }
        .task(id: editando) {
            guard editando, enfocarAlAbrir else { return }
            
            try? await Task.sleep(for: .milliseconds(450))
            enfocado = true
        }
    }
}

struct FilaDeFecha: View {
    let titulo: String
    @Binding var iso: String
    let editando: Bool

    private static let utc = TimeZone(identifier: "UTC") ?? .current

    var body: some View {
        if editando, let dia = Fechas.fecha(iso) {
            HStack {
                DatePicker(titulo, selection: Binding(get: { dia }, set: { nueva in
                    var c = Calendar(identifier: .gregorian)
                    c.timeZone = Self.utc
                    let p = c.dateComponents([.year, .month, .day], from: nueva)
                    iso = String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
                }), in: ...Date(), displayedComponents: .date)
                    .environment(\.timeZone, Self.utc)
                    .environment(\.locale, Locale(identifier: "es_ES"))
                Button("Quitar la fecha", systemImage: "xmark.circle.fill") { iso = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.apoyo)
            }
        } else {
            LabeledContent(titulo) {
                if editando {
                    Button("Elegir el día") { iso = Fechas.iso(Date()) }
                } else {
                    Text(iso.isEmpty ? "Sin poner" : "\(Formato.diaCorto(iso)) de \(iso.prefix(4))")
                }
            }
        }
    }
}

struct FilaDeBanda: View {
    let aviso: (texto: String, bien: Bool)

    var body: some View {
        Section {
            Banda(aviso)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }
}

struct FilaDeEstado: View {
    let error: String?

    var body: some View {
        if let error {
            Vacio(icono: "wifi.exclamationmark", titulo: "No se ha podido cargar", detalle: error)
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, Diseno.hueco3)
        }
    }
}

struct EntradaDeAjustes: Identifiable {
    let titulo: String
    
    let donde: String
    let icono: String
    let color: Color
    
    let palabras: String
    let camino: [DestinoAjuste]

    var id: String { donde + titulo }
}

enum IndiceDeAjustes {
    
    static func todas(plataformas: [(clave: String, nombre: String, aMano: Bool)]) -> [EntradaDeAjustes] {
        var l: [EntradaDeAjustes] = []
        func e(_ titulo: String, _ donde: String, _ icono: String, _ color: Color,
               _ palabras: String, _ camino: DestinoAjuste...) {
            l.append(.init(titulo: titulo, donde: donde.isEmpty ? "Ajustes" : "Ajustes › " + donde,
                           icono: icono, color: color, palabras: palabras, camino: camino))
        }
        e("Información personal", "Cuenta", "person.text.rectangle.fill", .gray,
          "nombre foto correo telefono perfil", .cuenta, .informacion)
        e("Seguridad", "Cuenta", "key.fill", .gray,
          "privacidad sesiones aparatos perfiles contraseña cambiar", .cuenta, .seguridad)
        e("Face ID y código", "Cuenta", "faceid", .gray,
          "cara bloqueo desbloquear cerrojo", .cuenta, .faceID)
        e("Cerrar sesión", "Cuenta", "rectangle.portrait.and.arrow.right", .red, "salir", .cuenta)

        for p in plataformas {
            let color = Diseno.colorDePlataforma(p.clave), icono = icono(de: p.clave)
            let destino = DestinoAjuste.plataforma(p.clave)
            e(p.nombre, "", icono, color, "plataforma ajustes", destino)
            if p.clave == "plataforma1" {
                e("Euros por dólar de Monedero", p.nombre, icono, color, "cambio monedero euro", destino)
                e("Comisiones de Monedero", p.nombre, icono, color, "recibir banco transferencia", destino)
                e("Dólares por token", p.nombre, icono, color, "valor tokens", destino)
                e("Comisión y adelantos", p.nombre, icono, color, "cobro adelantar extra", destino)
                e("Cuándo te pagan", p.nombre, icono, color, "quincena minimo ciclo", destino)
                e("Precio de encargos y club", p.nombre, icono, color, "premium observar tokens minuto", destino)
                e("Importar ganancias", p.nombre, icono, color, "historial json archivo datos antes", destino)
                e("Seguidores que ya tenías", p.nombre, icono, color, "followers", destino)
            } else if p.clave == "tienda" {
                e("Comprobar los pagos en tokens", p.nombre, icono, color, "cobro automatico propina", destino)
                e("Canal", p.nombre, "megaphone.fill", .orange,
                  "suscriptores avisar directo bienvenida publicar", destino, .canal)
                e("Códigos", p.nombre, "ticket.fill", .pink, "descuento promo encargocodigo", destino, .codigos)
                e("Vídeos", p.nombre, "film.fill", .indigo, "pregrabados categoria precio", destino, .videos)
                e("Borrar pedidos", p.nombre, "trash.fill", .red, "historial", destino, .borrarPedidos)
            } else {
                e("Cómo te paga \(p.nombre)", p.nombre, icono, color,
                  "metodo sepa monedero tarjeta comision minimo semana cambio", destino)
                e("Datos de antes de \(p.nombre)", p.nombre, icono, color,
                  "historico importar datos antes", destino)
            }
        }

        e("Objetivo al día", "Reserva", "drop.fill", .blue, "reserva hucha meta", .reserva)
        e("Ahorro de cada ganancia", "Reserva", "drop.fill", .blue, "porcentaje reserva", .reserva)
        e("Saldo de la reserva", "Reserva", "drop.fill", .blue, "corregir empezar", .reserva)
        e("Cuota de autónomo", "Impuestos", "building.columns.fill", .indigo, "seguridad social alta", .impuestos)
        e("Gastos automáticos", "Impuestos", "building.columns.fill", .indigo,
          "dificil justificacion comisiones", .impuestos)
        e("Deducción del 130 e IVA de antes", "Impuestos", "building.columns.fill", .indigo,
          "303 compensar hacienda", .impuestos)
        e("Cuenta de la gestoría", "Impuestos", "building.columns.fill", .indigo, "correo contraseña gestoria", .impuestos)
        e("Clientes y proveedores", "Impuestos", "person.2.fill", .indigo, "contactos nif", .impuestos, .contactos)
        e("Clave del lector", "Impuestos", "building.columns.fill", .indigo, "api leer gastos", .impuestos)

        e("Notificaciones", "", "bell.badge.fill", .red,
          "avisos alistarme descansar pedido semana reserva hora", .notificaciones)
        e("Temas", "", "paintpalette.fill", .cyan, "colores fondo foto aspecto", .temas)
        e("Contraseñas", "", "lock.rectangle.stack.fill", .gray, "claves guardadas llavero", .claves)
        e("Logs y errores", "", "ladybug.fill", .orange,
          "fallos reportar servidor espacio almacenamiento version", .registro)
        return l
    }

    static func icono(de clave: String) -> String {
        switch clave {
        case "tienda": return "paperplane.fill"
        case "plataforma1", "plataforma2": return "video.fill"
        default: return "circlebadge.2.fill"
        }
    }

    static func llano(_ t: String) -> String {
        t.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
    }

    static func buscar(_ texto: String, en lista: [EntradaDeAjustes]) -> [EntradaDeAjustes] {
        let pedidas = llano(texto).split(separator: " ")
        guard !pedidas.isEmpty else { return [] }
        func casa(_ donde: String) -> Bool {
            let suyas = llano(donde).split { !$0.isLetter && !$0.isNumber }
            return pedidas.allSatisfy { p in suyas.contains { $0.hasPrefix(p) } }
        }
        let porNombre = lista.filter { casa($0.titulo) }
        let ids = Set(porNombre.map(\.id))
        return porNombre + lista.filter {
            !ids.contains($0.id) && casa($0.titulo + " " + $0.donde + " " + $0.palabras)
        }
    }
}
