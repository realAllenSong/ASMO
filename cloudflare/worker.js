// Static assets answer a Range request with the whole file (200), and Safari
// will not play a video without 206 Partial Content, which GitHub Pages gives.
// Only the video paths listed in run_worker_first (wrangler.jsonc) reach this;
// everything else is served as a plain static asset.
export default {
  async fetch(request, env) {
    const range = request.headers.get("Range");
    if (!range || request.method !== "GET") return withRanges(await env.ASSETS.fetch(request));
    const headers = new Headers(request.headers);
    headers.delete("Range");
    const res = await env.ASSETS.fetch(new Request(request.url, { headers }));
    if (res.status !== 200) return res;
    const body = await res.arrayBuffer();
    const size = body.byteLength;
    const out = new Headers(res.headers);
    out.set("Accept-Ranges", "bytes");
    const m = /^bytes=(\d*)-(\d*)$/.exec(range.trim());
    if (!m || (m[1] === "" && m[2] === "")) return new Response(body, { status: 200, headers: out });
    let start;
    let end;
    if (m[1] === "") {
      start = Math.max(0, size - Number(m[2]));
      end = size - 1;
    } else {
      start = Number(m[1]);
      end = m[2] === "" ? size - 1 : Math.min(Number(m[2]), size - 1);
    }
    if (start >= size || start > end) {
      out.set("Content-Range", `bytes */${size}`);
      out.delete("Content-Length");
      return new Response(null, { status: 416, headers: out });
    }
    out.set("Content-Range", `bytes ${start}-${end}/${size}`);
    out.set("Content-Length", String(end - start + 1));
    return new Response(body.slice(start, end + 1), { status: 206, headers: out });
  },
};

function withRanges(res) {
  if (res.status !== 200) return res;
  const out = new Response(res.body, res);
  out.headers.set("Accept-Ranges", "bytes");
  return out;
}
