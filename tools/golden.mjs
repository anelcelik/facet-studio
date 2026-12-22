// Writes ios/FacetCore/Tests/FacetCoreTests/Resources/golden.json from the web
// page's geometry (reference/geometry.js), for the Swift tests to compare with.
//   node tools/golden.mjs
import { createRequire } from "node:module";
import { writeFileSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const G = require(join(here, "..", "reference", "geometry.js"));

const cases = [];
const shapes = ["globe", "egg", "barrel"];
const sizes = [120, 170, 215];
const walls = [1.2, 1.8, 3.0];
const sockets = ["E27", "E14"];
for (const shape of shapes)
  for (const size of sizes)
    for (let level = 1; level <= 6; level++)
      for (const wall of walls)
        for (const socket of sockets) {
          // Every combination of the smaller grid, plus the full vertex list for a few.
          G.configure({ wall, socket });
          const m = G.buildShade(shape, size, level);
          const fits = {};
          for (const [key, b0] of Object.entries(G.BULBS)) {
            const b = { ...b0, top: b0.top - G.SOCKETS[socket].drop };
            const f = G.bulbFit(m, b);
            fits[key] = { gap: Number.isFinite(f.gap) ? f.gap : null, over: f.over, passes: f.passes };
          }
          const full = (size === 170 && wall === 1.8 && socket === "E27" && (level === 1 || level === 6)) ||
                       (shape === "egg" && size === 215 && level === 4 && wall === 3.0 && socket === "E14");
          const stl = G.toSTL(m.tris);
          cases.push({
            shape, size, level, wall, socket,
            S: m.S, N: m.N, triangles: m.tris.length / 3,
            volume: m.volume, overhang: m.overhang,
            width: m.width, depth: m.depth, height: m.height,
            topOpening: m.topOpening, innerProfile: m.innerProfile,
            stlBytes: stl.length,
            stlHead: Buffer.from(stl.slice(0, 84)).toString("base64"),
            vertices: full ? m.tris.flat().map(x => Math.round(x * 1e6) / 1e6) : null,
            fits
          });
        }

const out = join(here, "..", "ios", "FacetCore", "Tests", "FacetCoreTests", "Resources", "golden.json");
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ generated: "reference/geometry.js", cases }));
console.log(cases.length + " cases, " + cases.filter(c => c.vertices).length + " with full vertices -> " + out);
