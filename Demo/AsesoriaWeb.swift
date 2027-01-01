import SwiftUI
import WebKit

struct AccesoAsesoria {
    let guion: String
    let config: [String: Any]

    static func pedir(testigo: String?) async -> AccesoAsesoria? {
        guard let j = try? await API.pedir("api/impuestos/asesoria/web", testigo: testigo),
              j["activo"] as? Bool == true, let guion = j["guion"] as? String,
              let config = j["config"] as? [String: Any] else { return nil }
        return AccesoAsesoria(guion: guion, config: config)
    }

    private func texto(_ k: String) -> String { config[k] as? String ?? "" }
    var inicio: URL? { URL(string: texto("inicio")) }
    var gasto: URL? { URL(string: texto("gasto")) }

    func esSuya(_ url: URL?) -> Bool {
        let dominio = texto("dominio")
        guard let url, url.scheme == "https", let casa = url.host()?.lowercased(),
              !dominio.isEmpty else { return false }
        return casa == dominio || casa.hasSuffix("." + dominio)
    }
}

struct CuentaAsesoria: Codable {
    var correo: String
    var clave: String

    private static var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.example.panel",
         kSecAttrAccount as String: "cuenta-asesoria"]
    }

    static func leer() -> CuentaAsesoria? {
        var consulta = base
        consulta[kSecReturnData as String] = true
        consulta[kSecMatchLimit as String] = kSecMatchLimitOne
        var salida: AnyObject?
        guard SecItemCopyMatching(consulta as CFDictionary, &salida) == errSecSuccess,
              let datos = salida as? Data else { return nil }
        return try? JSONDecoder().decode(CuentaAsesoria.self, from: datos)
    }

    func guardar() -> Bool {
        guard let datos = try? JSONEncoder().encode(self) else { return false }
        SecItemDelete(Self.base as CFDictionary)
        var nueva = Self.base
        nueva[kSecValueData as String] = datos
        nueva[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(nueva as CFDictionary, nil) == errSecSuccess
    }

    static func borrar() { SecItemDelete(base as CFDictionary) }
}

struct HojaCuentaAsesoria: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    @State private var correo = ""
    @State private var clave = ""
    @State private var hay = false
    @State private var activo: Bool?
    @State private var aviso: String?

    private var completa: Bool {
        !correo.trimmingCharacters(in: .whitespaces).isEmpty && !clave.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                if let aviso { Text(aviso).font(.footnote).foregroundStyle(Diseno.rojo) }
                Section {
                    TextField("Correo", text: $correo)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField(hay ? "Contraseña nueva" : "Contraseña", text: $clave)
                        .textContentType(.password)
                } footer: {
                    Text(activo == false
                         ? "Se guarda solo en este iPhone. La app no la usará hasta que la gestoría dé permiso."
                         : "Se guarda solo en este iPhone.")
                }
                if hay {
                    Button("Quitar la cuenta", role: .destructive) {
                        CuentaAsesoria.borrar()
                        VistaAsesoria.olvidarSesion()
                        cerrar()
                    }
                }
            }
            .navigationTitle("Cuenta de la gestoría")
            .navigationBarTitleDisplayMode(.inline)
            .salidaDelTeclado()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { cerrar() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        let c = CuentaAsesoria(correo: correo.trimmingCharacters(in: .whitespaces), clave: clave)
                        if c.guardar() { cerrar() } else { aviso = "No se ha podido guardar en el llavero." }
                    } label: { MarcaConfirmar(trabajando: false) }
                    .disabled(!completa)
                }
            }
            .task {
                #if !MAQUETA
                if let c = CuentaAsesoria.leer() { correo = c.correo; hay = true }
                #endif
                activo = await AccesoAsesoria.pedir(testigo: sesion.testigo) != nil
            }
        }
    }
}

struct ArchivoDeGasto {
    let datos: Data

    var paraLaWeb: [String: Any] {
        let pdf = datos.starts(with: Data("%PDF-".utf8))
        let png = datos.starts(with: [0x89, 0x50, 0x4E, 0x47])
        let ext = pdf ? "pdf" : png ? "png" : "jpg"
        return ["base64": datos.base64EncodedString(), "nombre": "factura.\(ext)",
                "tipo": pdf ? "application/pdf" : png ? "image/png" : "image/jpeg"]
    }
}

enum TrabajoAsesoria {
    case gasto([String: Any], ArchivoDeGasto?)
    case excel(URL)
}

@Observable @MainActor
final class NavegadorAsesoria: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    enum Estado: Equatable {
        case abriendo, entrando, entraTu(String), buscando, rellenando, relleno([String]), bajando
        case fallo(String)
    }

    private(set) var estado = Estado.abriendo
    @ObservationIgnored let web: WKWebView
    @ObservationIgnored private let acceso: AccesoAsesoria
    @ObservationIgnored private let trabajo: TrabajoAsesoria
    @ObservationIgnored private let alBajar: (Data) -> Void
    @ObservationIgnored private var intentado: Date?
    @ObservationIgnored private var hecho = false
    @ObservationIgnored private var pedido = false
    @ObservationIgnored private var tranquila = 0
    @ObservationIgnored private var destino: URL?

    init(acceso: AccesoAsesoria, trabajo: TrabajoAsesoria, alBajar: @escaping (Data) -> Void) {
        self.acceso = acceso
        self.trabajo = trabajo
        self.alBajar = alBajar
        let c = WKWebViewConfiguration()
        
        c.websiteDataStore = WKWebsiteDataStore(forIdentifier: VistaAsesoria.almacen)
        web = WKWebView(frame: .zero, configuration: c)
        super.init()
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
    }

    func trabajar() async {
        guard let principio = { if case .gasto = trabajo { acceso.gasto } else { acceso.inicio } }() else {
            estado = .fallo("Falta la dirección de la gestoría.")
            return
        }
        web.load(URLRequest(url: principio))
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(700))
            if hecho || Task.isCancelled { return }
            guard !web.isLoading, acceso.esSuya(web.url) else { continue }
            switch await llamar("return g.mirar(C);") as? String {
            case "entrar": await entrar()
            case "formulario": await rellenar()
            case "otra": await otraPagina(principio)
            default: break
            }
        }
    }

    private func entrar() async {
        tranquila = 0
        if let intentado {
            if Date().timeIntervalSince(intentado) > 7 { estado = .entraTu("No ha dejado entrar: hazlo tú aquí.") }
            return
        }
        guard let c = CuentaAsesoria.leer() else {
            estado = .entraTu("Entra con tu cuenta.")
            return
        }
        intentado = Date()
        estado = .entrando
        let ido = await llamar("return await g.entrar(C, correo, clave);",
                               ["correo": c.correo, "clave": c.clave]) as? Bool ?? false
        if !ido { estado = .entraTu("No encuentro cómo entrar: hazlo tú aquí.") }
    }

    private func otraPagina(_ principio: URL) async {
        
        tranquila += 1
        guard tranquila >= 4 else { return }
        switch trabajo {
        case .gasto:
            
            if intentado != nil, !pedido, web.url?.path() != principio.path() {
                pedido = true
                tranquila = 0
                web.load(URLRequest(url: principio))
            } else {
                estado = .buscando
            }
        case .excel(let url):
            guard !pedido else { return }
            pedido = true
            estado = .bajando
            web.load(URLRequest(url: url))
        }
    }

    private func rellenar() async {
        guard case .gasto(let datos, let archivo) = trabajo, !hecho else { return }
        hecho = true            
        estado = .rellenando
        try? await Task.sleep(for: .milliseconds(500))
        let r = await llamar("return await g.rellenar(C, datos, archivo);",
                             ["datos": datos, "archivo": archivo?.paraLaWeb ?? NSNull()]) as? [String: Any]
        guard let r else {
            estado = .fallo("No se ha podido rellenar. Cierra y copia los datos.")
            return
        }
        var faltan = r["faltan"] as? [String] ?? []
        if archivo == nil { faltan.append("archivo") }
        estado = .relleno(faltan)
    }

    private func llamar(_ codigo: String, _ datos: [String: Any] = [:]) async -> Any? {
        guard acceso.esSuya(web.url) else { return nil }
        return try? await web.callAsyncJavaScript("const g = \(acceso.guion);\n\(codigo)",
                                                  arguments: datos.merging(["C": acceso.config]) { a, _ in a },
                                                  in: nil, contentWorld: .world(name: "Ingresos"))
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { webView.load(URLRequest(url: url)) }
        return nil              
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard case .excel = trabajo, pedido, navigationResponse.isForMainFrame else { return navigationResponse.canShowMIMEType ? .allow : .cancel }
        if navigationResponse.canShowMIMEType {
            hecho = true
            estado = .fallo("Gestoría no ha dado el Excel.")
            return .cancel
        }
        return .download
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: any Error) {
        
        let e = error as NSError
        if e.domain == NSURLErrorDomain, e.code != NSURLErrorCancelled { estado = .fallo(e.localizedDescription) }
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String) async -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).xlsx")
        destino = url
        return url
    }

    func downloadDidFinish(_ download: WKDownload) {
        hecho = true
        guard let destino, let datos = try? Data(contentsOf: destino) else {
            estado = .fallo("No se ha podido bajar el Excel.")
            return
        }
        try? FileManager.default.removeItem(at: destino)
        alBajar(datos)
    }

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        hecho = true
        estado = .fallo("No se ha podido bajar el Excel.")
    }
}

struct VistaAsesoria: UIViewRepresentable {
    static let almacen = UUID(uuidString: "6F6E6C79-7461-4E6F-A778-6F6E6C797461")!
    let web: WKWebView

    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ vista: WKWebView, context: Context) {}

    @MainActor
    static func olvidarSesion() {
        WKWebsiteDataStore(forIdentifier: almacen)
            .removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
    }
}

struct PantallaAsesoria: View {
    @Environment(\.dismiss) private var cerrar
    @State private var navegador: NavegadorAsesoria

    init(acceso: AccesoAsesoria, trabajo: TrabajoAsesoria, alBajar: @escaping (Data) -> Void = { _ in }) {
        _navegador = State(initialValue: NavegadorAsesoria(acceso: acceso, trabajo: trabajo, alBajar: alBajar))
    }

    var body: some View {
        NavigationStack {
            VistaAsesoria(web: navegador.web)
                .ignoresSafeArea(.container, edges: .bottom)
                .safeAreaInset(edge: .top, spacing: 0) {
                    HStack(spacing: Diseno.hueco2) {
                        if trabajando { ProgressView().controlSize(.small) }
                        Text(texto).font(.subheadline).foregroundStyle(alerta ? Diseno.naranja : .primary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal).padding(.vertical, Diseno.hueco1)
                    .background(.bar)
                    .animation(.smooth(duration: 0.25), value: navegador.estado)
                }
                .navigationTitle("Gestoría")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { cerrar() } }
                }
        }
        .interactiveDismissDisabled()
        .task { await navegador.trabajar() }
    }

    private var trabajando: Bool {
        [.abriendo, .entrando, .rellenando, .bajando].contains(navegador.estado)
    }

    private var alerta: Bool {
        switch navegador.estado {
        case .fallo, .entraTu: true
        case .relleno(let faltan): !faltan.isEmpty
        default: false
        }
    }

    private var texto: String {
        switch navegador.estado {
        case .abriendo: return "Abriendo Gestoría"
        case .entrando: return "Entrando"
        case .entraTu(let t), .fallo(let t): return t
        case .buscando: return "Abre el formulario del gasto y se rellena solo."
        case .rellenando: return "Rellenando"
        case .bajando: return "Bajando el Excel"
        case .relleno(let faltan):
            guard !faltan.isEmpty else { return "Relleno. Revísalo y guárdalo." }
            let n = faltan.map { Self.nombres[$0] ?? $0 }
            return "Pon tú: \(n.formatted(.list(type: .and).locale(Locale(identifier: "es_ES")))). Revísalo y guárdalo."
        }
    }

    private static let nombres = ["proveedor": "el proveedor", "nif": "el NIF", "numero": "el número",
                                  "fecha": "la fecha", "tipo": "el tipo de gasto", "concepto": "el concepto",
                                  "base": "la base", "iva": "el IVA", "total": "el total",
                                  "archivo": "la factura adjunta"]
}
