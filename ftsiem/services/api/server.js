// FTSIEM API - iskelet. Yalnızca sağlık ve bağımlılık kontrolü sunar; sıfır bağımlılık.
const http = require("http");
const net = require("net");

const PORT = Number(process.env.PORT || 8081);

function tcpCheck(host, port, timeoutMs = 1500) {
  return new Promise((resolve) => {
    const s = net.connect({ host, port });
    const done = (ok) => { s.destroy(); resolve(ok); };
    s.setTimeout(timeoutMs, () => done(false));
    s.on("connect", () => done(true));
    s.on("error", () => done(false));
  });
}

function target(urlStr, defPort) {
  try { const u = new URL(urlStr); return { host: u.hostname, port: Number(u.port || defPort) }; }
  catch { return null; }
}

http.createServer(async (req, res) => {
  res.setHeader("Content-Type", "application/json");
  if (req.url === "/health") {
    res.end(JSON.stringify({ status: "ok", service: "ftsiem-api" }));
  } else if (req.url === "/health/deps") {
    const deps = {
      postgres: target(process.env.DATABASE_URL || "", 5432),
      wazuh_api: target(process.env.WAZUH_API_URL || "", 55000),
      indexer: target(process.env.INDEXER_URL || "", 9200),
      object_storage: target(process.env.S3_ENDPOINT || "", 9000),
    };
    const out = {};
    for (const [name, t] of Object.entries(deps)) out[name] = t ? await tcpCheck(t.host, t.port) : null;
    res.end(JSON.stringify({ status: "ok", deps: out }));
  } else {
    res.statusCode = 404;
    res.end(JSON.stringify({ error: "not_found" }));
  }
}).listen(PORT, () => console.log(`ftsiem-api listening on ${PORT}`));
