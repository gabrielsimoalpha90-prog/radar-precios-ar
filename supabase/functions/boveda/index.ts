// Bóveda de credenciales para GitHub Actions (sin secretos guardados en GitHub).
//
// Cada workflow presenta su token OIDC firmado por GitHub en el header
// "x-github-oidc". Se verifica la firma (JWKS de GitHub), el emisor, la audiencia,
// el repositorio, la rama main y el archivo del workflow. Solo entonces se entrega
// la credencial pedida, usando la service role desde el servidor.
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5.9.6";
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const REPO = "gabrielsimoalpha90-prog/radar-precios-ar";
const ISSUER = "https://token.actions.githubusercontent.com";
const AUDIENCIA = "radar-precios-ar-supabase";
const JWKS = createRemoteJWKSet(new URL(`${ISSUER}/.well-known/jwks`));

// Qué workflow puede pedir qué cosa.
const PERMISOS: Record<string, string[]> = {
  credencial_ingesta: ["sepa-ingesta.yml", "imagenes.yml", "feeds.yml"],
  obtener: ["android.yml", "ios.yml"],
  guardar_si_falta: ["android.yml", "ios.yml"],
};
const CLAVES_PERMITIDAS = /^(android|ios)_[a-z0-9_]{2,40}$/;

function respuesta(cuerpo: unknown, estado = 200): Response {
  return new Response(JSON.stringify(cuerpo), {
    status: estado,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

function archivoWorkflow(claims: Record<string, unknown>): string | null {
  const ref = String(claims.job_workflow_ref ?? claims.workflow_ref ?? "");
  const prefijo = `${REPO}/.github/workflows/`;
  const sufijo = "@refs/heads/main";
  if (!ref.startsWith(prefijo) || !ref.endsWith(sufijo)) return null;
  return ref.slice(prefijo.length, ref.length - sufijo.length);
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return respuesta({ error: "Método no permitido" }, 405);

  const token = req.headers.get("x-github-oidc") ?? "";
  let claims: Record<string, unknown>;
  try {
    const { payload } = await jwtVerify(token, JWKS, { issuer: ISSUER, audience: AUDIENCIA });
    claims = payload as Record<string, unknown>;
  } catch (_) {
    return respuesta({ error: "Token OIDC inválido" }, 401);
  }
  if (claims.repository !== REPO || claims.ref !== "refs/heads/main") {
    return respuesta({ error: "Repositorio o rama no autorizados" }, 403);
  }
  const workflow = archivoWorkflow(claims);

  let pedido: { accion?: string; clave?: string; valor?: string };
  try {
    pedido = await req.json();
  } catch (_) {
    return respuesta({ error: "Cuerpo JSON inválido" }, 400);
  }
  const accion = pedido.accion ?? "";
  if (!workflow || !(PERMISOS[accion] ?? []).includes(workflow)) {
    return respuesta({ error: `El workflow ${workflow ?? "?"} no puede pedir "${accion}"` }, 403);
  }

  const url = Deno.env.get("SUPABASE_URL");
  const clave = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !clave) return respuesta({ error: "Función sin configuración del servidor" }, 500);
  const sb = createClient(url, clave, { auth: { persistSession: false, autoRefreshToken: false } });

  if (accion === "credencial_ingesta") {
    const { data, error } = await sb.rpc("rotar_credencial_ingesta");
    if (error || !data) return respuesta({ error: "No se pudo generar la credencial" }, 500);
    return respuesta({ usuario: "sepa_ingestor", password: data });
  }

  const nombre = pedido.clave ?? "";
  if (!CLAVES_PERMITIDAS.test(nombre)) return respuesta({ error: "Clave no permitida" }, 400);

  if (accion === "obtener") {
    const { data, error } = await sb.rpc("boveda_obtener", { p_clave: nombre });
    if (error) return respuesta({ error: "No se pudo leer la bóveda" }, 500);
    return respuesta({ clave: nombre, valor: data ?? null });
  }

  if (accion === "guardar_si_falta") {
    if (typeof pedido.valor !== "string" || pedido.valor.length === 0) {
      return respuesta({ error: "Falta el valor" }, 400);
    }
    const { data, error } = await sb.rpc("boveda_guardar_si_falta", { p_clave: nombre, p_valor: pedido.valor });
    if (error) return respuesta({ error: "No se pudo guardar" }, 500);
    return respuesta({ clave: nombre, guardado: data === true });
  }

  return respuesta({ error: "Acción desconocida" }, 400);
});
