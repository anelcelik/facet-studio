import Foundation

extension ShadeModel {
  /// Binary STL, as the web page writes it: 80-byte header, triangle count, then per triangle
  /// the unit normal, three corners (32-bit floats, little endian) and a zero attribute.
  public func stlData(header: String = "Facet Studio lamp shade") -> Data {
    let n = triangleCount
    var bytes = [UInt8](repeating: 0, count: 84 + n * 50)
    for (i, ch) in header.utf8.prefix(80).enumerated() { bytes[i] = ch }
    func put32(_ v: UInt32, _ o: Int) {
      bytes[o] = UInt8(v & 0xFF); bytes[o + 1] = UInt8((v >> 8) & 0xFF)
      bytes[o + 2] = UInt8((v >> 16) & 0xFF); bytes[o + 3] = UInt8(v >> 24)
    }
    put32(UInt32(n), 80)
    var o = 84
    for t in 0..<n {
      let a = triangles[t * 3], b = triangles[t * 3 + 1], c = triangles[t * 3 + 2]
      var nr = cross(b - a, c - a)
      let l = (nr.x * nr.x + nr.y * nr.y + nr.z * nr.z).squareRoot()
      nr /= (l == 0 ? 1 : l)
      for v in [nr, a, b, c] {
        put32(Float(v.x).bitPattern, o); put32(Float(v.y).bitPattern, o + 4); put32(Float(v.z).bitPattern, o + 8)
        o += 12
      }
      o += 2  // attribute byte count stays 0
    }
    return Data(bytes)
  }

  /// Corners and face normals for flat-shaded drawing: three vertices per triangle,
  /// each with its triangle's normal, as x, y, z floats.
  public func flatShaded() -> (positions: [Float], normals: [Float]) {
    var pos = [Float](), nor = [Float]()
    pos.reserveCapacity(triangles.count * 3); nor.reserveCapacity(triangles.count * 3)
    var t = 0
    while t < triangles.count {
      let a = triangles[t], b = triangles[t + 1], c = triangles[t + 2]
      t += 3
      var n = cross(b - a, c - a)
      let l = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
      n /= (l == 0 ? 1 : l)
      for v in [a, b, c] {
        pos.append(Float(v.x)); pos.append(Float(v.y)); pos.append(Float(v.z))
        nor.append(Float(n.x)); nor.append(Float(n.y)); nor.append(Float(n.z))
      }
    }
    return (pos, nor)
  }

  /// Corners and normals for smooth-shaded drawing of the finely meshed finishes: each corner's
  /// normal is the area-weighted average of the triangles around it that face about the same
  /// way (within `creaseDegrees`), so the rim and plate edges stay crisp.
  public func smoothShaded(creaseDegrees: Double = 50) -> (positions: [Float], normals: [Float]) {
    struct Key: Hashable { let x: Int64, y: Int64, z: Int64 }
    func key(_ v: Vec3) -> Key { Key(x: Int64((v.x * 1e4).rounded()), y: Int64((v.y * 1e4).rounded()), z: Int64((v.z * 1e4).rounded())) }
    let count = triangles.count / 3
    var faceN = [Vec3](repeating: .zero, count: count)   // area-weighted (not unit)
    var unitN = [Vec3](repeating: .zero, count: count)
    var vid = [Int](repeating: 0, count: triangles.count)
    var ids: [Key: Int] = [:]
    ids.reserveCapacity(triangles.count / 3)
    var around: [[Int]] = []
    for f in 0..<count {
      let a = triangles[f * 3], b = triangles[f * 3 + 1], c = triangles[f * 3 + 2]
      let n = cross(b - a, c - a)
      faceN[f] = n
      let l = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
      unitN[f] = l == 0 ? .zero : n / l
      for k in 0..<3 {
        let kk = key(triangles[f * 3 + k])
        let id: Int
        if let e = ids[kk] { id = e } else { id = around.count; ids[kk] = id; around.append([]) }
        vid[f * 3 + k] = id
        around[id].append(f)
      }
    }
    let cosLimit = cos(creaseDegrees * Double.pi / 180)
    var pos = [Float](), nor = [Float]()
    pos.reserveCapacity(triangles.count * 3); nor.reserveCapacity(triangles.count * 3)
    for f in 0..<count {
      for k in 0..<3 {
        var n = Vec3.zero
        for g in around[vid[f * 3 + k]] where dot(unitN[f], unitN[g]) >= cosLimit { n += faceN[g] }
        let l = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
        n = l == 0 ? unitN[f] : n / l
        let v = triangles[f * 3 + k]
        pos.append(Float(v.x)); pos.append(Float(v.y)); pos.append(Float(v.z))
        nor.append(Float(n.x)); nor.append(Float(n.y)); nor.append(Float(n.z))
      }
    }
    return (pos, nor)
  }

  /// The facet lines drawn over the preview (like three.js EdgesGeometry): edges where the two
  /// triangles meeting there differ by more than `thresholdDegrees`, plus open edges.
  /// Returned as pairs of points.
  public func featureEdges(thresholdDegrees: Double = 8) -> [Vec3] {
    struct Key: Hashable { let x: Int64, y: Int64, z: Int64 }
    func key(_ v: Vec3) -> Key { Key(x: Int64((v.x * 1e4).rounded()), y: Int64((v.y * 1e4).rounded()), z: Int64((v.z * 1e4).rounded())) }
    struct EdgeKey: Hashable { let a: Key, b: Key }
    var seen: [EdgeKey: (a: Vec3, b: Vec3, normal: Vec3, count: Int, keep: Bool)] = [:]
    let cosLimit = cos(thresholdDegrees * Double.pi / 180)
    var order: [EdgeKey] = []
    var t = 0
    while t < triangles.count {
      let v = [triangles[t], triangles[t + 1], triangles[t + 2]]
      t += 3
      var n = cross(v[1] - v[0], v[2] - v[0])
      let l = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
      if l == 0 { continue }
      n /= l
      for e in 0..<3 {
        let p = v[e], q = v[(e + 1) % 3]
        let kp = key(p), kq = key(q)
        if kp == kq { continue }
        // Undirected: the same edge from both sides gets one key.
        let ek = (kp.x, kp.y, kp.z) < (kq.x, kq.y, kq.z) ? EdgeKey(a: kp, b: kq) : EdgeKey(a: kq, b: kp)
        if var s = seen[ek] {
          s.count += 1
          s.keep = dot(s.normal, n) <= cosLimit
          seen[ek] = s
        } else {
          seen[ek] = (p, q, n, 1, true)
          order.append(ek)
        }
      }
    }
    var out: [Vec3] = []
    for ek in order {
      guard let s = seen[ek], s.keep || s.count == 1 else { continue }
      out.append(s.a); out.append(s.b)
    }
    return out
  }
}
