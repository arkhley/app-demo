import SwiftUI

struct EntroEnElBanco: View {
    @Environment(Sesion.self) private var sesion
    let mes: String
    var plataforma = "todo"

    var abrir: String? = nil
    var plataformaAbrir: String? = nil
    
    var alGuardar: (() async -> Void)? = nil

    @State private var yaAbierta = false
    @State private var euros: Double = 0
    @State private var lista: [Transferencia] = []
    @State private var estado: Carga<Bool> = .cargando
    
    @State private var apuntando: Transferencia?

    struct Transferencia: Identifiable, Equatable {
        let fecha: String
        let nombre: String
        let tokens: Int
        let brutoUSD: Double
        let comisionUSD: Double
        let netoUSD: Double
        let euros: Double
        let enDinero: Bool
        
        var detalle: String = ""

        var plataforma: String = ""
        
        var euros_reales: Bool = false

        var eurosMercado: Double = 0

        var metodo: String = ""
        
        var cambio: Double = 0
        var cambioReal: Bool = false
        
        var cambioMinimo: Bool = false
        var convertido: String = ""
        var id: String { "\(fecha)|\(nombre)|\(detalle)|\(euros)" }

        init(_ j: [String: Any]) {
            func n(_ k: String) -> Double { (j[k] as? NSNumber)?.doubleValue ?? 0 }
            func t(_ k: String) -> String { j[k] as? String ?? "" }
            func si(_ k: String) -> Bool { j[k] as? Bool ?? false }
            fecha = t("fecha"); nombre = t("nombre"); tokens = j["tokens"] as? Int ?? 0
            brutoUSD = n("bruto_usd"); comisionUSD = n("comision_usd"); netoUSD = n("neto_usd")
            euros = n("euros"); enDinero = si("en_dinero"); detalle = t("detalle")
            plataforma = t("plataforma"); euros_reales = si("euros_reales")
            eurosMercado = n("euros_mercado"); metodo = t("metodo"); cambio = n("cambio")
            cambioReal = si("cambio_real"); cambioMinimo = si("cambio_minimo"); convertido = t("convertido")
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch estado {
                case .cargando:
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                case .error(let qué):
                    Vacio(icono: "wifi.exclamationmark", titulo: "No se ha podido cargar", detalle: qué)
                        .frame(maxWidth: .infinity).padding(.top, Diseno.hueco5)
                case .vacio:
                    Vacio(icono: "building.columns", titulo: "Ese mes no entró nada")
                        .frame(maxWidth: .infinity).padding(.top, Diseno.hueco5)
                default:
                    cabecera
                    VStack(spacing: 0) {
                        ForEach(Array(lista.enumerated()), id: \.element.id) { i, t in
                            if i > 0 { Divider().padding(.leading, 22) }
                            fila(t)
                        }
                    }
                    .padding(.top, Diseno.hueco3)
                }
            }
            .padding(.horizontal, Diseno.margen)
            .padding(.bottom, Diseno.hueco5)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background { CampoJoya(joya: .cobros) }
        .refreshable { await cargar() }
        .sheet(item: $apuntando) { t in
            HojaCobroReal(transferencia: t) {
                await cargar()
                await alGuardar?()
            }
        }
        .navigationTitle("Entró en el banco")
        .navigationBarTitleDisplayMode(.inline)
        .task { await cargar() }
    }

    private var cabecera: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(CobrosHucha.nombreDelMes(mes, conAño: true).capitalizandoPrimera)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Marcador.apoyo)
            CifraDelMes(euros: euros)
            Text(lista.count == 1 ? "1 transferencia" : "\(lista.count) transferencias")
                .font(.subheadline).foregroundStyle(Marcador.apoyo).monospacedDigit()
        }
        .padding(.top, Diseno.hueco2)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func fila(_ t: Transferencia) -> some View {
        let fila = HStack(alignment: .top, spacing: Diseno.hueco2) {
            PuntoDeArea(color: Diseno.colorDePlataforma(t.plataforma))
                .frame(width: 12)
                .padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.nombre)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text(pieDe(t))
                    .font(.footnote)
                    .foregroundStyle(Marcador.apoyo)
                    .lineLimit(2)
            }
            Spacer(minLength: Diseno.hueco1)
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 4) {
                    if t.euros_reales {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(.white, Diseno.verdeRelleno)
                            .accessibilityLabel("Lo que llegó al banco")
                    }
                    Text(Formato.euros(t.euros))
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.primary)
                }
                if !t.enDinero {
                    Text(Formato.dolares(t.netoUSD))
                        .font(.caption).monospacedDigit()
                        .foregroundStyle(Marcador.apoyo)
                }
            }
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        if t.enDinero {
            fila.accessibilityElement(children: .combine)
        } else {
            Button { apuntando = t } label: { fila }
                .buttonStyle(Hundirse())
                .accessibilityHint("Apuntar lo que llegó al banco")
        }
    }

    private func pieDe(_ t: Transferencia) -> String {
        var partes = [Fechas.corta(t.fecha)]
        if t.enDinero {
            if !t.detalle.isEmpty { partes.append(t.detalle) }
        } else {
            partes.append(Formato.tokens(t.tokens))
            partes.append("bruto " + Formato.dolares(t.brutoUSD))
            if t.comisionUSD > 0 {
                partes.append("−" + Formato.dolares(t.comisionUSD) + " de comisión")
            }
        }
        return partes.joined(separator: " · ")
    }

    private func cargar() async {
        do {
            let j = try await API.pedir("api/mes/\(mes)?plataforma=\(plataforma)", testigo: sesion.testigo)
            let b = j["banco"] as? [String: Any]
            euros = (b?["euros"] as? NSNumber)?.doubleValue ?? 0
            lista = ((b?["lista"] as? [[String: Any]]) ?? []).map(Transferencia.init)
            
            if let f = abrir, !yaAbierta,
               let t = lista.first(where: {
                   $0.fecha == f && (plataformaAbrir == nil || $0.plataforma == plataformaAbrir)
               }) {
                yaAbierta = true
                apuntando = t
            }
            estado = lista.isEmpty ? .vacio : .listo(true)
        } catch {
            estado.fallar(error)
        }
    }
}

private struct HojaCobroReal: View {
    let transferencia: EntroEnElBanco.Transferencia
    let alGuardar: () async -> Void

    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    @State private var importe = ""
    @State private var guardando = false
    @State private var aviso: (texto: String, bien: Bool)?

    private var esMonedero: Bool { transferencia.metodo == "monedero" }

    private func linea(_ titulo: String, _ valor: String, fuerte: Bool = false,
                       gris: Bool = false) -> some View {
        HStack {
            Text(titulo).font(fuerte ? .subheadline.weight(.semibold) : .subheadline)
            Spacer()
            Text(valor)
                .font(fuerte ? .subheadline.weight(.semibold) : .subheadline)
                .foregroundStyle(gris ? .secondary : .primary)
                .monospacedDigit()
        }
    }

    private func dolares(_ v: Double) -> String {
        Formato.euros(v).replacingOccurrences(of: "€", with: "$")
    }

    private var cadenaMonedero: some View {
        Tarjeta {
            VStack(alignment: .leading, spacing: 6) {
                Text(transferencia.nombre).font(.headline)
                Text(bonita(transferencia.fecha))
                    .font(.subheadline).foregroundStyle(.secondary)
                Divider()
                linea("\(Formato.tokens(transferencia.tokens, unidad: "tokens"))",
                      dolares(transferencia.brutoUSD))
                linea("Comisiones", "−" + dolares(transferencia.comisionUSD), gris: true)
                linea("Neto", dolares(transferencia.netoUSD))
                linea(transferencia.cambioReal
                        ? "Cambio de Monedero el \(Formato.diaCorto(transferencia.convertido))"
                        : transferencia.cambioMinimo ? "Cambio de Monedero (mínimo)"
                        : "Cambio de Monedero (estimado)",
                      String(format: "%.4f", transferencia.cambio).replacingOccurrences(of: ".", with: ","),
                      gris: !transferencia.cambioReal)
                Divider()
                linea(transferencia.cambioMinimo ? "Recibido, como mínimo" : "Recibido",
                      Formato.euros(transferencia.euros), fuerte: true)
                if transferencia.cambioMinimo {
                    Text("Faltan los céntimos que dejaste en Monedero: el extracto no dice cuántos "
                         + "dólares costó la transferencia.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("Como si lo transfirieras todo: lo que dejes en Monedero también es tuyo.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Diseno.hueco3) {
                    if esMonedero {
                        cadenaMonedero
                    } else {
                    Tarjeta {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(transferencia.nombre).font(.headline)
                            Text(bonita(transferencia.fecha))
                                .font(.subheadline).foregroundStyle(.secondary)
                            Divider()
                            HStack {
                                Text("La plataforma te mandó").font(.subheadline)
                                Spacer()
                                Text(Formato.dolares(transferencia.netoUSD))
                                    .font(.subheadline.weight(.medium)).monospacedDigit()
                            }
                            HStack {
                                Text("La app calcula").font(.subheadline)
                                Spacer()
                                Text(Formato.euros(transferencia.euros))
                                    .font(.subheadline).foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }

                    Tarjeta {
                        VStack(alignment: .leading, spacing: Diseno.hueco2) {
                            Campo(titulo: "Lo que llegó a tu banco (€)", valor: $importe,
                                  teclado: .decimalPad, pista: "0,00")
                            Text("Con esto la app aprende qué parte del cambio de mercado te "
                                 + "llega de verdad, y lo aplica sola a partir de ahora.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }

                    if let aviso { Banda(texto: aviso.texto, bien: aviso.bien) }
                    }
                }
                .padding(Diseno.margen)
            }
            .fondoDePantalla()
            .salidaDelTeclado()
            .navigationTitle(esMonedero ? "Detalle" : "Lo que te llegó")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(role: .close) { cerrar() } }
                if !esMonedero { ToolbarItem(placement: .topBarTrailing) {

                    Button {
                        Task { await guardar() }
                    } label: {
                        MarcaConfirmar(trabajando: guardando)
                    }
                    .disabled(importe.isEmpty || guardando)
                } }
            }
        }
    }

    private func bonita(_ iso: String) -> String {
        let p = iso.split(separator: "-")
        guard p.count == 3, let d = Int(p[2]), let m = Int(p[1]) else { return iso }
        let meses = ["enero","febrero","marzo","abril","mayo","junio","julio","agosto",
                     "septiembre","octubre","noviembre","diciembre"]
        return "\(d) de \(meses[max(0, min(11, m - 1))]) de \(p[0])"
    }

    private func guardar() async {
        guardando = true
        defer { guardando = false }
        do {
            let j = try await API.pedir("api/transferencias/real", metodo: "POST",
                                        cuerpo: ["plataforma": transferencia.plataforma,
                                                 "fecha": transferencia.fecha,
                                                 "euros": importe],
                                        testigo: sesion.testigo)
            let ok = j["ok"] as? Bool ?? false
            aviso = (j["mensaje"] as? String ?? "Apuntado.", ok)
            if ok {
                await alGuardar()
                try? await Task.sleep(for: .seconds(1.2))
                cerrar()
            }
        } catch {
            aviso = (error.localizedDescription, false)
        }
    }
}
