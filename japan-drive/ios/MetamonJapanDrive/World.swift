import UIKit
import SceneKit

// MARK: - Small math helpers

func clampf(_ v: Float, _ lo: Float, _ hi: Float) -> Float { min(hi, max(lo, v)) }
func lerpf(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
func dist2(_ ax: Float, _ az: Float, _ bx: Float, _ bz: Float) -> Float {
    let dx = ax - bx, dz = az - bz
    return (dx * dx + dz * dz).squareRoot()
}
func angleWrap(_ a: Float) -> Float {
    var v = a
    while v > Float.pi { v -= 2 * Float.pi }
    while v < -Float.pi { v += 2 * Float.pi }
    return v
}
func angleLerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
    a + angleWrap(b - a) * clampf(t, 0, 1)
}

struct RNG {
    var s: UInt64
    init(_ seed: UInt64) { s = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> Float {
        s ^= s << 13; s ^= s >> 7; s ^= s << 17
        return Float(s % 100000) / 100000.0
    }
    mutating func range(_ lo: Float, _ hi: Float) -> Float { lo + next() * (hi - lo) }
    mutating func pick<T>(_ arr: [T]) -> T { arr[Int(next() * Float(arr.count)) % arr.count] }
}

struct Col {
    var r: Float, g: Float, b: Float
    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    init(hex: Int) {
        r = Float((hex >> 16) & 0xFF) / 255
        g = Float((hex >> 8) & 0xFF) / 255
        b = Float(hex & 0xFF) / 255
    }
    func scaled(_ f: Float) -> Col { Col(clampf(r * f, 0, 1), clampf(g * f, 0, 1), clampf(b * f, 0, 1)) }
    func mixed(_ o: Col, _ t: Float) -> Col {
        Col(lerpf(r, o.r, t), lerpf(g, o.g, t), lerpf(b, o.b, t))
    }
}

// MARK: - Merged mesh builder (one draw call for the whole static world)

final class MeshBuilder {
    var pos: [SCNVector3] = []
    var nor: [SCNVector3] = []
    var col: [Float] = []
    var idx: [Int32] = []

    func tri(_ a: SCNVector3, _ b: SCNVector3, _ c: SCNVector3, _ color: Col) {
        let ux = b.x - a.x, uy = b.y - a.y, uz = b.z - a.z
        let vx = c.x - a.x, vy = c.y - a.y, vz = c.z - a.z
        var nx = uy * vz - uz * vy
        var ny = uz * vx - ux * vz
        var nz = ux * vy - uy * vx
        let len = (nx * nx + ny * ny + nz * nz).squareRoot()
        if len > 0.00001 { nx /= len; ny /= len; nz /= len } else { ny = 1 }
        let base = Int32(pos.count)
        for p in [a, b, c] {
            pos.append(p)
            nor.append(SCNVector3(nx, ny, nz))
            col.append(contentsOf: [color.r, color.g, color.b, 1])
        }
        idx.append(contentsOf: [base, base + 1, base + 2])
    }

    func quad(_ a: SCNVector3, _ b: SCNVector3, _ c: SCNVector3, _ d: SCNVector3, _ color: Col) {
        tri(a, b, c, color)
        tri(a, c, d, color)
    }

    /// Flat quad on the ground plane (y may differ per corner for ramps).
    func groundQuad(_ x1: Float, _ z1: Float, _ y1: Float,
                    _ x2: Float, _ z2: Float, _ y2: Float,
                    _ x3: Float, _ z3: Float, _ y3: Float,
                    _ x4: Float, _ z4: Float, _ y4: Float, _ color: Col) {
        quad(SCNVector3(x1, y1, z1), SCNVector3(x4, y4, z4),
             SCNVector3(x3, y3, z3), SCNVector3(x2, y2, z2), color)
    }

    /// Axis/yaw-aligned box. size = full extents. Optional darker roof.
    func box(cx: Float, cy: Float, cz: Float,
             sx: Float, sy: Float, sz: Float,
             yaw: Float = 0, color: Col, roof: Col? = nil) {
        let hx = sx / 2, hy = sy / 2, hz = sz / 2
        let cs = cos(yaw), sn = sin(yaw)
        func corner(_ lx: Float, _ ly: Float, _ lz: Float) -> SCNVector3 {
            SCNVector3(cx + lx * cs + lz * sn, cy + ly, cz - lx * sn + lz * cs)
        }
        let b0 = corner(-hx, -hy, -hz), b1 = corner(hx, -hy, -hz)
        let b2 = corner(hx, -hy, hz), b3 = corner(-hx, -hy, hz)
        let t0 = corner(-hx, hy, -hz), t1 = corner(hx, hy, -hz)
        let t2 = corner(hx, hy, hz), t3 = corner(-hx, hy, hz)
        quad(t0, t3, t2, t1, roof ?? color.scaled(1.08))          // top
        quad(b1, b0, t0, t1, color.scaled(0.82))                  // north (-z)
        quad(b3, b2, t2, t3, color.scaled(0.96))                  // south (+z)
        quad(b2, b1, t1, t2, color.scaled(1.0))                   // east (+x)
        quad(b0, b3, t3, t0, color.scaled(0.72))                  // west (-x)
    }

    /// Box beam between two points (tower legs, cables, antennae).
    func beam(_ p1: SCNVector3, _ p2: SCNVector3, _ t: Float, _ color: Col) {
        var dx = p2.x - p1.x, dy = p2.y - p1.y, dz = p2.z - p1.z
        let len = max(0.001, (dx * dx + dy * dy + dz * dz).squareRoot())
        dx /= len; dy /= len; dz /= len
        // side = dir x up (fallback to x axis when vertical)
        var sx = dz, sy: Float = 0, sz = -dx
        var sl = (sx * sx + sz * sz).squareRoot()
        if sl < 0.01 { sx = 1; sz = 0; sl = 1 }
        sx /= sl; sz /= sl
        // up2 = side x dir
        let ux = sy * dz - sz * dy
        let uy = sz * dx - sx * dz
        let uz = sx * dy - sy * dx
        func corner(_ p: SCNVector3, _ a: Float, _ b: Float) -> SCNVector3 {
            SCNVector3(p.x + (sx * a + ux * b) * t,
                       p.y + (sy * a + uy * b) * t,
                       p.z + (sz * a + uz * b) * t)
        }
        let a0 = corner(p1, -1, -1), a1 = corner(p1, 1, -1)
        let a2 = corner(p1, 1, 1), a3 = corner(p1, -1, 1)
        let b0 = corner(p2, -1, -1), b1 = corner(p2, 1, -1)
        let b2 = corner(p2, 1, 1), b3 = corner(p2, -1, 1)
        quad(a0, a1, b1, b0, color.scaled(0.85))
        quad(a1, a2, b2, b1, color)
        quad(a2, a3, b3, b2, color.scaled(0.95))
        quad(a3, a0, b0, b3, color.scaled(0.75))
        quad(b0, b1, b2, b3, color.scaled(1.05))
    }

    /// Cone / pyramid with `seg` sides. baseY at bottom.
    func cone(cx: Float, baseY: Float, cz: Float, radius: Float, height: Float,
              color: Col, seg: Int = 8, yaw: Float = 0, capColor: Col? = nil, capFrac: Float = 0) {
        let apex = SCNVector3(cx, baseY + height, cz)
        for i in 0..<seg {
            let a1 = yaw + Float(i) / Float(seg) * 2 * Float.pi
            let a2 = yaw + Float(i + 1) / Float(seg) * 2 * Float.pi
            let p1 = SCNVector3(cx + cos(a1) * radius, baseY, cz + sin(a1) * radius)
            let p2 = SCNVector3(cx + cos(a2) * radius, baseY, cz + sin(a2) * radius)
            let shade: Float = 0.82 + 0.18 * abs(sin(a1 + 0.6))
            if capColor != nil && capFrac > 0 {
                let t = 1 - capFrac
                let m1 = SCNVector3(lerpf(p1.x, apex.x, t), lerpf(p1.y, apex.y, t), lerpf(p1.z, apex.z, t))
                let m2 = SCNVector3(lerpf(p2.x, apex.x, t), lerpf(p2.y, apex.y, t), lerpf(p2.z, apex.z, t))
                quad(p2, p1, m1, m2, color.scaled(shade))
                tri(m2, m1, apex, capColor!.scaled(shade + 0.05))
            } else {
                tri(p2, p1, apex, color.scaled(shade))
            }
        }
    }

    func cylinder(cx: Float, baseY: Float, cz: Float, radius: Float, height: Float,
                  color: Col, seg: Int = 10, topRadius: Float? = nil) {
        let tr = topRadius ?? radius
        for i in 0..<seg {
            let a1 = Float(i) / Float(seg) * 2 * Float.pi
            let a2 = Float(i + 1) / Float(seg) * 2 * Float.pi
            let b1 = SCNVector3(cx + cos(a1) * radius, baseY, cz + sin(a1) * radius)
            let b2 = SCNVector3(cx + cos(a2) * radius, baseY, cz + sin(a2) * radius)
            let t1 = SCNVector3(cx + cos(a1) * tr, baseY + height, cz + sin(a1) * tr)
            let t2 = SCNVector3(cx + cos(a2) * tr, baseY + height, cz + sin(a2) * tr)
            let shade: Float = 0.8 + 0.2 * abs(sin(a1 + 0.6))
            quad(b2, b1, t1, t2, color.scaled(shade))
            tri(SCNVector3(cx, baseY + height, cz), t2, t1, color.scaled(1.05))
        }
    }

    func sphere(cx: Float, cy: Float, cz: Float, rx: Float, ry: Float, rz: Float,
                color: Col, seg: Int = 10, rings: Int = 6) {
        for r in 0..<rings {
            let v1 = Float(r) / Float(rings) * Float.pi
            let v2 = Float(r + 1) / Float(rings) * Float.pi
            for i in 0..<seg {
                let a1 = Float(i) / Float(seg) * 2 * Float.pi
                let a2 = Float(i + 1) / Float(seg) * 2 * Float.pi
                func pt(_ a: Float, _ v: Float) -> SCNVector3 {
                    SCNVector3(cx + cos(a) * sin(v) * rx, cy + cos(v) * ry, cz + sin(a) * sin(v) * rz)
                }
                let shade: Float = 0.85 + 0.15 * sin(v1)
                quad(pt(a1, v1), pt(a2, v1), pt(a2, v2), pt(a1, v2), color.scaled(shade))
            }
        }
    }

    func geometry() -> SCNGeometry {
        let posSrc = SCNGeometrySource(vertices: pos)
        let norSrc = SCNGeometrySource(normals: nor)
        let colData = col.withUnsafeBufferPointer { Data(buffer: $0) }
        let colSrc = SCNGeometrySource(data: colData, semantic: .color,
                                       vectorCount: pos.count,
                                       usesFloatComponents: true,
                                       componentsPerVector: 4,
                                       bytesPerComponent: 4,
                                       dataOffset: 0, dataStride: 16)
        let elem = SCNGeometryElement(indices: idx, primitiveType: .triangles)
        let geo = SCNGeometry(sources: [posSrc, norSrc, colSrc], elements: [elem])
        let mat = SCNMaterial()
        mat.diffuse.contents = UIColor.white
        mat.lightingModel = .lambert
        mat.isDoubleSided = true
        geo.materials = [mat]
        return geo
    }

    func node() -> SCNNode { SCNNode(geometry: geometry()) }
}

// MARK: - Japan data (scaled-down archipelago, lon/lat based)

/// World units: x east, z south. 1 unit ≈ 0.71 km.
func ll(_ lon: Float, _ lat: Float) -> (x: Float, z: Float) {
    ((lon - 137.0) * 176.0, -(lat - 36.5) * 220.0)
}

struct City {
    let name: String
    let lon: Float, lat: Float
    let radius: Float
    let buildings: Int
    let maxH: Float
    var x: Float { ll(lon, lat).x }
    var z: Float { ll(lon, lat).z }
}

let CITIES: [City] = [
    City(name: "札幌", lon: 141.35, lat: 43.06, radius: 95, buildings: 260, maxH: 46),
    City(name: "函館", lon: 140.73, lat: 41.77, radius: 55, buildings: 110, maxH: 26),
    City(name: "青森", lon: 140.74, lat: 40.82, radius: 55, buildings: 110, maxH: 26),
    City(name: "仙台", lon: 140.87, lat: 38.27, radius: 80, buildings: 220, maxH: 42),
    City(name: "新潟", lon: 139.06, lat: 37.92, radius: 65, buildings: 150, maxH: 34),
    City(name: "金沢", lon: 136.65, lat: 36.56, radius: 60, buildings: 140, maxH: 30),
    City(name: "長野", lon: 138.19, lat: 36.65, radius: 55, buildings: 120, maxH: 28),
    City(name: "東京", lon: 139.767, lat: 35.681, radius: 135, buildings: 520, maxH: 78),
    City(name: "横浜", lon: 139.64, lat: 35.44, radius: 80, buildings: 230, maxH: 52),
    City(name: "静岡", lon: 138.38, lat: 34.98, radius: 60, buildings: 140, maxH: 32),
    City(name: "名古屋", lon: 136.91, lat: 35.17, radius: 95, buildings: 300, maxH: 56),
    City(name: "京都", lon: 135.77, lat: 35.01, radius: 75, buildings: 210, maxH: 30),
    City(name: "大阪", lon: 135.50, lat: 34.69, radius: 105, buildings: 380, maxH: 64),
    City(name: "神戸", lon: 135.20, lat: 34.69, radius: 70, buildings: 190, maxH: 44),
    City(name: "広島", lon: 132.46, lat: 34.39, radius: 75, buildings: 200, maxH: 40),
    City(name: "高松", lon: 134.04, lat: 34.34, radius: 55, buildings: 120, maxH: 30),
    City(name: "松山", lon: 132.77, lat: 33.84, radius: 55, buildings: 120, maxH: 28),
    City(name: "高知", lon: 133.53, lat: 33.56, radius: 50, buildings: 100, maxH: 26),
    City(name: "北九州", lon: 130.88, lat: 33.88, radius: 65, buildings: 160, maxH: 36),
    City(name: "福岡", lon: 130.40, lat: 33.59, radius: 85, buildings: 260, maxH: 48),
    City(name: "長崎", lon: 129.87, lat: 32.75, radius: 55, buildings: 130, maxH: 30),
    City(name: "熊本", lon: 130.71, lat: 32.80, radius: 60, buildings: 140, maxH: 32),
    City(name: "鹿児島", lon: 130.56, lat: 31.59, radius: 60, buildings: 140, maxH: 32),
    City(name: "那覇", lon: 127.68, lat: 26.21, radius: 60, buildings: 150, maxH: 30),
]

func cityIndex(_ name: String) -> Int { CITIES.firstIndex { $0.name == name } ?? 0 }

/// Highway edges between cities (bridges appear automatically over water).
let ROUTES: [(String, String)] = [
    ("函館", "札幌"), ("青森", "函館"), ("青森", "仙台"), ("仙台", "東京"),
    ("仙台", "新潟"), ("新潟", "東京"), ("新潟", "金沢"), ("金沢", "京都"),
    ("金沢", "長野"), ("長野", "東京"), ("長野", "名古屋"),
    ("東京", "横浜"), ("横浜", "静岡"), ("静岡", "名古屋"),
    ("名古屋", "京都"), ("京都", "大阪"), ("大阪", "神戸"),
    ("神戸", "広島"), ("広島", "北九州"), ("北九州", "福岡"),
    ("福岡", "熊本"), ("熊本", "鹿児島"), ("熊本", "長崎"),
    ("広島", "松山"), ("松山", "高松"), ("高松", "高知"),
    ("高松", "神戸"), ("大阪", "高松"), ("鹿児島", "那覇"),
    ("札幌", "青森"),
]

// Simplified coastlines (lon, lat), clockwise-ish.
let LAND_LL: [[(Float, Float)]] = [
    // 北海道
    [(140.35, 41.72), (140.85, 42.30), (141.60, 42.38), (142.60, 42.05),
     (143.70, 42.00), (144.40, 43.00), (145.80, 43.30), (145.75, 44.35),
     (144.30, 44.08), (143.30, 44.55), (142.00, 45.40), (141.68, 45.42),
     (141.90, 44.00), (141.35, 43.32), (140.50, 43.32), (139.95, 42.62),
     (140.10, 42.10)],
    // 本州
    [(140.35, 41.28), (141.50, 41.32), (141.55, 40.52), (141.95, 39.92),
     (141.62, 38.32), (141.02, 37.80), (140.92, 36.80), (140.42, 35.72),
     (140.18, 35.02), (139.88, 35.22), (139.72, 35.50), (139.66, 35.34),
     (139.62, 35.12), (139.15, 35.30), (138.95, 34.62), (138.72, 34.95),
     (138.40, 35.02), (137.40, 34.62), (136.88, 34.62), (136.92, 35.08),
     (136.62, 34.55), (136.20, 33.92), (135.75, 33.45), (135.15, 33.72),
     (135.38, 34.58), (135.20, 34.72), (134.70, 34.66), (133.92, 34.62),
     (132.45, 34.38), (131.90, 34.02), (130.95, 33.96), (131.70, 34.45),
     (132.85, 35.45), (133.35, 35.55), (134.30, 35.62), (135.20, 35.75),
     (135.78, 35.52), (136.10, 35.78), (136.72, 36.82), (137.32, 37.45),
     (136.98, 37.02), (138.20, 37.82), (139.05, 37.92), (139.82, 38.92),
     (140.02, 39.92), (140.42, 40.92)],
    // 四国
    [(134.78, 34.22), (134.20, 33.95), (133.62, 33.45), (133.02, 32.72),
     (132.48, 33.45), (132.75, 33.86), (133.62, 34.16), (134.42, 34.26)],
    // 九州
    [(130.95, 33.96), (131.65, 33.55), (131.90, 32.80), (131.66, 31.35),
     (130.65, 31.02), (130.18, 31.72), (130.20, 32.58), (129.86, 32.76),
     (130.28, 33.26), (130.40, 33.62)],
    // 沖縄本島
    [(127.62, 26.10), (127.85, 26.30), (128.05, 26.55), (128.28, 26.88),
     (128.10, 26.92), (127.85, 26.62), (127.68, 26.38), (127.55, 26.18)],
    // 淡路島
    [(134.85, 34.55), (134.95, 34.72), (134.78, 34.62), (134.72, 34.50)],
    // 佐渡
    [(138.35, 38.05), (138.55, 38.25), (138.30, 38.30), (138.18, 38.12)],
    // 奄美大島
    [(129.35, 28.15), (129.55, 28.38), (129.40, 28.45), (129.25, 28.28)],
    // 種子島・屋久島
    [(130.95, 30.55), (131.05, 30.75), (130.92, 30.78), (130.88, 30.62)],
    [(130.48, 30.32), (130.62, 30.42), (130.50, 30.48), (130.42, 30.38)],
]

let LAND: [[(x: Float, z: Float)]] = LAND_LL.map { poly in poly.map { ll($0.0, $0.1) } }

func pointInPolygon(_ x: Float, _ z: Float, _ poly: [(x: Float, z: Float)]) -> Bool {
    var inside = false
    var j = poly.count - 1
    for i in 0..<poly.count {
        let xi = poly[i].x, zi = poly[i].z
        let xj = poly[j].x, zj = poly[j].z
        if (zi > z) != (zj > z) {
            let xInt = xi + (z - zi) / (zj - zi) * (xj - xi)
            if x < xInt { inside.toggle() }
        }
        j = i
    }
    return inside
}

func isLand(_ x: Float, _ z: Float) -> Bool {
    for poly in LAND where pointInPolygon(x, z, poly) { return true }
    return false
}

// MARK: - Colliders & roads

struct Collider {
    var x: Float, z: Float, hx: Float, hz: Float, yaw: Float
}

struct RoadSample { var x: Float, z: Float, y: Float }
struct Road {
    var samples: [RoadSample] = []
    var length: Float = 0
    var cum: [Float] = []   // cumulative length at each sample
}

final class WorldData {
    var colliders: [Collider] = []
    var grid: [Int64: [Int]] = [:]
    var roads: [Road] = []
    var mountainCircles: [(x: Float, z: Float, r: Float)] = []
    let landY: Float = 2.0

    func addCollider(_ c: Collider) {
        let idx = colliders.count
        colliders.append(c)
        let cell: Float = 60
        let r = max(c.hx, c.hz) + 4
        let x0 = Int(floor((c.x - r) / cell)), x1 = Int(floor((c.x + r) / cell))
        let z0 = Int(floor((c.z - r) / cell)), z1 = Int(floor((c.z + r) / cell))
        for cx in x0...x1 {
            for cz in z0...z1 {
                let key = (Int64(cx + 1000) << 32) | Int64(cz + 1000)
                grid[key, default: []].append(idx)
            }
        }
    }

    func nearbyColliders(x: Float, z: Float) -> [Int] {
        let cell: Float = 60
        let cx = Int(floor(x / cell)), cz = Int(floor(z / cell))
        var out: [Int] = []
        for dx in -1...1 {
            for dz in -1...1 {
                let key = (Int64(cx + dx + 1000) << 32) | Int64(cz + dz + 1000)
                if let list = grid[key] { out.append(contentsOf: list) }
            }
        }
        return out
    }

    /// Height of the drivable surface and whether it is a road.
    func surface(x: Float, z: Float, currentY: Float = 999) -> (y: Float, onRoad: Bool, onLand: Bool) {
        // Nearest highway sample segment
        var bestD: Float = 1e9
        var bestY: Float = landY
        for road in roads {
            let s = road.samples
            if s.count < 2 { continue }
            // coarse reject by endpoints bounding is skipped; ~30 roads fine
            for i in 0..<(s.count - 1) {
                let ax = s[i].x, az = s[i].z, bx = s[i + 1].x, bz = s[i + 1].z
                let abx = bx - ax, abz = bz - az
                let len2 = abx * abx + abz * abz
                if len2 < 0.01 { continue }
                var t = ((x - ax) * abx + (z - az) * abz) / len2
                t = clampf(t, 0, 1)
                let px = ax + abx * t, pz = az + abz * t
                let d = dist2(x, z, px, pz)
                if d < bestD {
                    bestD = d
                    bestY = lerpf(s[i].y, s[i + 1].y, t)
                }
            }
        }
        let land = isLand(x, z)
        if bestD < 7.5 && !(land && bestY - currentY > 4.5) {
            return (bestY, true, land)
        }
        // City ground pads count as paved
        for c in CITIES {
            if dist2(x, z, c.x, c.z) < c.radius * 0.92 {
                return (landY + 0.12, true, true)
            }
        }
        if land { return (landY, false, true) }
        return (0.2, false, false)   // water
    }
}

// MARK: - Ear clipping triangulation for land polygons

func triangulate(_ polyIn: [(x: Float, z: Float)]) -> [(Int, Int, Int)] {
    var poly = polyIn
    // signed area; make CCW in xz-plane (x right, z down-screen) consistently
    var area: Float = 0
    for i in 0..<poly.count {
        let a = poly[i], b = poly[(i + 1) % poly.count]
        area += a.x * b.z - b.x * a.z
    }
    var order = Array(0..<poly.count)
    if area < 0 { order.reverse(); poly.reverse() }
    func cross(_ a: (x: Float, z: Float), _ b: (x: Float, z: Float), _ c: (x: Float, z: Float)) -> Float {
        (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
    }
    func inTri(_ p: (x: Float, z: Float), _ a: (x: Float, z: Float),
               _ b: (x: Float, z: Float), _ c: (x: Float, z: Float)) -> Bool {
        let d1 = cross(a, b, p), d2 = cross(b, c, p), d3 = cross(c, a, p)
        return d1 > 0.01 && d2 > 0.01 && d3 > 0.01
    }
    var tris: [(Int, Int, Int)] = []
    var guardCount = 0
    while order.count > 3 && guardCount < 4000 {
        guardCount += 1
        var clipped = false
        for i in 0..<order.count {
            let iPrev = order[(i + order.count - 1) % order.count]
            let iCur = order[i]
            let iNext = order[(i + 1) % order.count]
            let a = poly[iPrev], b = poly[iCur], c = poly[iNext]
            if cross(a, b, c) <= 0 { continue }   // reflex (for CCW order)
            var ear = true
            for j in order where j != iPrev && j != iCur && j != iNext {
                if inTri(poly[j], a, b, c) { ear = false; break }
            }
            if ear {
                tris.append((iPrev, iCur, iNext))
                order.remove(at: i)
                clipped = true
                break
            }
        }
        if !clipped { break }
    }
    if order.count == 3 { tris.append((order[0], order[1], order[2])) }
    // Map back: indices refer to possibly-reversed poly; return points via closure below
    _ = poly
    return tris.map { t in
        if area < 0 {
            let n = polyIn.count
            return (n - 1 - t.0, n - 1 - t.1, n - 1 - t.2)
        }
        return t
    }
}

// MARK: - World construction

final class WorldBuilder {
    let mesh = MeshBuilder()
    let data = WorldData()
    var rng = RNG(20261225)
    var exclusions: [(x: Float, z: Float, r: Float)] = []

    func excluded(_ x: Float, _ z: Float) -> Bool {
        for e in exclusions where dist2(x, z, e.x, e.z) < e.r { return true }
        return false
    }

    func build() -> SCNNode {
        buildOcean()
        buildLand()
        buildRoads()
        buildCities()
        buildLandmarks()
        buildNature()
        return mesh.node()
    }

    func buildOcean() {
        let sea = Col(hex: 0x1B6FB8)
        mesh.quad(SCNVector3(-2600, 0, -2800), SCNVector3(-2600, 0, 3200),
                  SCNVector3(2600, 0, 3200), SCNVector3(2600, 0, -2800), sea)
        // whitecaps
        var r = RNG(777)
        for _ in 0..<420 {
            let x = r.range(-2300, 2300), z = r.range(-2500, 2900)
            if isLand(x, z) { continue }
            let w = r.range(6, 20)
            mesh.quad(SCNVector3(x - w, 0.09, z), SCNVector3(x - w, 0.09, z + 1.2),
                      SCNVector3(x + w, 0.09, z + 1.2), SCNVector3(x + w, 0.09, z),
                      Col(hex: 0xBFE3F5))
        }
    }

    func buildLand() {
        let greens = [Col(hex: 0x4E9B47), Col(hex: 0x5DA854), Col(hex: 0x3E8A42),
                      Col(hex: 0x6FB45E), Col(hex: 0x87B95C)]
        let sand = Col(hex: 0xD9C08A)
        var r = RNG(4242)
        for poly in LAND {
            let tris = triangulate(poly)
            for t in tris {
                let a = poly[t.0], b = poly[t.1], c = poly[t.2]
                let cx = (a.x + b.x + c.x) / 3, cz = (a.z + b.z + c.z) / 3
                var col = greens[Int(r.next() * Float(greens.count)) % greens.count]
                if cz < -1250 { col = col.mixed(Col(hex: 0xDCE8D8), 0.35) }  // Hokkaido pale
                if cz > 1900 { col = col.mixed(sand, 0.3) }                    // Okinawa warm
                _ = cx
                mesh.tri(SCNVector3(a.x, data.landY, a.z),
                         SCNVector3(c.x, data.landY, c.z),
                         SCNVector3(b.x, data.landY, b.z), col)
            }
            for i in 0..<poly.count {
                let a = poly[i], b = poly[(i + 1) % poly.count]
                mesh.quad(SCNVector3(a.x, data.landY, a.z), SCNVector3(b.x, data.landY, b.z),
                          SCNVector3(b.x, -3, b.z), SCNVector3(a.x, -3, a.z), sand.scaled(0.92))
            }
        }
        // fields / paddies patches
        let fieldCols = [Col(hex: 0x8FC45E), Col(hex: 0xC9D66B), Col(hex: 0xA8B85A),
                         Col(hex: 0x7FB069), Col(hex: 0xD9C26B)]
        var placed = 0, tries = 0
        while placed < 260 && tries < 3000 {
            tries += 1
            let x = r.range(-1700, 1700), z = r.range(-2000, 2400)
            if !isLand(x, z) { continue }
            var nearCity = false
            for c in CITIES where dist2(x, z, c.x, c.z) < c.radius { nearCity = true; break }
            if nearCity { continue }
            let w = r.range(26, 72), d = r.range(20, 55)
            let col = fieldCols[Int(r.next() * Float(fieldCols.count)) % fieldCols.count]
            mesh.quad(SCNVector3(x - w / 2, 2.07, z - d / 2), SCNVector3(x - w / 2, 2.07, z + d / 2),
                      SCNVector3(x + w / 2, 2.07, z + d / 2), SCNVector3(x + w / 2, 2.07, z - d / 2), col)
            placed += 1
        }
    }

    func buildRoads() {
        let asphalt = Col(hex: 0x33383E)
        let edge = Col(hex: 0xF2F2F2)
        let dash = Col(hex: 0xFFD94D)
        for (aName, bName) in ROUTES {
            let a = CITIES[cityIndex(aName)], b = CITIES[cityIndex(bName)]
            let total = dist2(a.x, a.z, b.x, b.z)
            let steps = max(4, Int(total / 22))
            var road = Road()
            var heights: [Float] = []
            let seaH: Float = (aName == "鹿児島" && bName == "那覇") ? 15 : 10
            for i in 0...steps {
                let t = Float(i) / Float(steps)
                let x = lerpf(a.x, b.x, t), z = lerpf(a.z, b.z, t)
                // gentle curve so highways are not dead straight
                let bend = sin(t * Float.pi) * total * 0.045
                let dx = b.x - a.x, dz = b.z - a.z
                let len = max(1, total)
                let px = x + (-dz / len) * bend
                let pz = z + (dx / len) * bend
                road.samples.append(RoadSample(x: px, z: pz, y: data.landY + 0.22))
                heights.append(isLand(px, pz) ? data.landY + 0.22 : seaH)
            }
            // smooth bridge ramps
            for _ in 0..<6 {
                var next = heights
                for i in 0..<heights.count {
                    let lo = heights[max(0, i - 1)], hi = heights[min(heights.count - 1, i + 1)]
                    next[i] = (lo + heights[i] * 2 + hi) / 4
                }
                heights = next
            }
            heights[0] = data.landY + 0.22
            heights[heights.count - 1] = data.landY + 0.22
            for i in 0..<road.samples.count { road.samples[i].y = heights[i] }
            road.cum = [0]
            for i in 1..<road.samples.count {
                let d = dist2(road.samples[i - 1].x, road.samples[i - 1].z,
                              road.samples[i].x, road.samples[i].z)
                road.length += d
                road.cum.append(road.length)
            }
            data.roads.append(road)
            drawRoad(road, width: 11, color: asphalt, edgeColor: edge, dashColor: dash)
        }
    }

    func drawRoad(_ road: Road, width: Float, color: Col, edgeColor: Col?, dashColor: Col?) {
        let s = road.samples
        guard s.count >= 2 else { return }
        for i in 0..<(s.count - 1) {
            let a = s[i], b = s[i + 1]
            var dx = b.x - a.x, dz = b.z - a.z
            let len = max(0.001, (dx * dx + dz * dz).squareRoot())
            dx /= len; dz /= len
            let px = -dz, pz = dx
            let hw = width / 2
            mesh.quad(SCNVector3(a.x + px * hw, a.y, a.z + pz * hw),
                      SCNVector3(b.x + px * hw, b.y, b.z + pz * hw),
                      SCNVector3(b.x - px * hw, b.y, b.z - pz * hw),
                      SCNVector3(a.x - px * hw, a.y, a.z - pz * hw), color)
            if let ec = edgeColor {
                for side: Float in [1, -1] {
                    let o = side * (hw - 0.55)
                    mesh.quad(SCNVector3(a.x + px * (o + 0.3), a.y + 0.03, a.z + pz * (o + 0.3)),
                              SCNVector3(b.x + px * (o + 0.3), b.y + 0.03, b.z + pz * (o + 0.3)),
                              SCNVector3(b.x + px * (o - 0.3), b.y + 0.03, b.z + pz * (o - 0.3)),
                              SCNVector3(a.x + px * (o - 0.3), a.y + 0.03, a.z + pz * (o - 0.3)), ec)
                }
            }
            if let dc = dashColor, i % 2 == 0 {
                mesh.quad(SCNVector3(a.x + px * 0.45, a.y + 0.04, a.z + pz * 0.45),
                          SCNVector3(b.x + px * 0.45, b.y + 0.04, b.z + pz * 0.45),
                          SCNVector3(b.x - px * 0.45, b.y + 0.04, b.z - pz * 0.45),
                          SCNVector3(a.x - px * 0.45, a.y + 0.04, a.z - pz * 0.45), dc)
            }
            // bridge pillars over water
            if a.y > 5 && i % 4 == 0 {
                mesh.cylinder(cx: a.x, baseY: -1, cz: a.z, radius: 1.7,
                              height: a.y, color: Col(hex: 0xB9C0C7), seg: 7)
                mesh.box(cx: a.x, cy: a.y - 1.1, cz: a.z, sx: width + 2, sy: 1.4, sz: 2.4,
                         yaw: atan2(dx, dz), color: Col(hex: 0x9AA3AC))
            }
        }
    }

    func buildCities() {
        // landmark exclusion zones first (Tokyo set in landmarks too)
        let tokyo = CITIES[cityIndex("東京")]
        exclusions.append((tokyo.x + 36, tokyo.z, 78))       // Tokyo Station + plaza
        exclusions.append((tokyo.x - 105, tokyo.z - 10, 82)) // Imperial Palace
        exclusions.append((tokyo.x - 58, tokyo.z + 118, 34)) // Tokyo Tower
        exclusions.append((tokyo.x + 92, tokyo.z - 96, 36))  // Skytree
        exclusions.append((tokyo.x + 150, tokyo.z + 175, 62))// Odaiba
        // Marunouchi avenue corridor (spawn + camera) must stay clear of buildings
        for dz in stride(from: Float(-105), through: Float(105), by: Float(26)) {
            exclusions.append((tokyo.x - 20, tokyo.z + dz, 30))
        }

        let palette = [0xD8DEE6, 0xB9C6D4, 0xE8E0D0, 0xC9B8A6, 0x9FB4C8, 0xE3E7EC,
                       0xC7CFD8, 0xD9C7B8, 0xA8BFD4, 0xF0EDE6, 0xB5A89A, 0x8FA8BC]
            .map { Col(hex: $0) }
        let roofs = [0x5A6470, 0x46505C, 0x6B7280, 0x7A6A5E].map { Col(hex: $0) }

        for city in CITIES {
            // city ground pad (reclaimed-land platform on the coast)
            mesh.cylinder(cx: city.x, baseY: 0, cz: city.z, radius: city.radius,
                          height: data.landY + 0.12, color: Col(hex: 0x9AA0A3), seg: 26)
            // street grid
            let street = Col(hex: 0x3A4046)
            var off = -city.radius
            while off <= city.radius {
                let half = (city.radius * city.radius - off * off)
                if half > 100 {
                    let ext = half.squareRoot() * 0.96
                    mesh.quad(SCNVector3(city.x + off - 4, 2.17, city.z - ext),
                              SCNVector3(city.x + off - 4, 2.17, city.z + ext),
                              SCNVector3(city.x + off + 4, 2.17, city.z + ext),
                              SCNVector3(city.x + off + 4, 2.17, city.z - ext), street)
                    mesh.quad(SCNVector3(city.x - ext, 2.18, city.z + off - 4),
                              SCNVector3(city.x - ext, 2.18, city.z + off + 4),
                              SCNVector3(city.x + ext, 2.18, city.z + off + 4),
                              SCNVector3(city.x + ext, 2.18, city.z + off - 4), street)
                }
                off += 36
            }
            // buildings in blocks between streets
            var placed = 0
            var attempts = 0
            while placed < city.buildings && attempts < city.buildings * 6 {
                attempts += 1
                let ang = rng.range(0, 2 * Float.pi)
                let rad = city.radius * 0.94 * (rng.next()).squareRoot()
                var dx = cos(ang) * rad
                var dz = sin(ang) * rad
                // snap into a block (streets every 36, keep 7 clear)
                func snap(_ v: Float) -> Float {
                    let block = (v / 36).rounded()
                    var local = v - block * 36
                    if abs(local) < 9 { local = local < 0 ? -9 - rng.range(0, 5) : 9 + rng.range(0, 5) }
                    return block * 36 + clampf(local, -13, 13)
                }
                dx = snap(dx); dz = snap(dz)
                let x = city.x + dx, z = city.z + dz
                if dist2(x, z, city.x, city.z) > city.radius * 0.97 { continue }
                if excluded(x, z) { continue }
                if dist2(x, z, city.x + 30, city.z + 30) < 30 { continue } // station
                let falloff = 1 - rad / (city.radius * 1.25)
                let h = 7 + pow(rng.next(), 1.6) * city.maxH * max(0.25, falloff)
                let w = rng.range(10, 20)
                let d = rng.range(10, 20)
                let yaw: Float = rng.next() < 0.85 ? 0 : rng.range(-0.4, 0.4)
                let col = palette[Int(rng.next() * Float(palette.count)) % palette.count]
                let roof = roofs[Int(rng.next() * Float(roofs.count)) % roofs.count]
                mesh.box(cx: x, cy: data.landY + h / 2, cz: z, sx: w, sy: h, sz: d,
                         yaw: yaw, color: col, roof: roof)
                // rooftop box on tall buildings
                if h > 30 {
                    mesh.box(cx: x, cy: data.landY + h + 1.6, cz: z, sx: w * 0.4, sy: 3.2,
                             sz: d * 0.4, yaw: yaw, color: roof)
                }
                // window stripes on the south face for taller blocks
                if h > 22 {
                    let winCol = Col(hex: 0x7FB2D9)
                    var wy = data.landY + 6
                    while wy < data.landY + h - 3 {
                        mesh.box(cx: x, cy: wy, cz: z + d / 2 + 0.12, sx: w * 0.82, sy: 1.5,
                                 sz: 0.25, yaw: yaw, color: winCol)
                        wy += 5.5
                    }
                }
                data.addCollider(Collider(x: x, z: z, hx: w / 2, hz: d / 2, yaw: yaw))
                placed += 1
            }
            // generic station building
            let sx = city.x + 30, sz = city.z + 30
            if !excluded(sx, sz) {
                mesh.box(cx: sx, cy: data.landY + 6, cz: sz, sx: 34, sy: 12, sz: 16,
                         color: Col(hex: 0xE8E2D4), roof: Col(hex: 0x3E6B8A))
                mesh.box(cx: sx, cy: data.landY + 13.5, cz: sz, sx: 38, sy: 3, sz: 20,
                         color: Col(hex: 0x3E6B8A))
                mesh.box(cx: sx, cy: data.landY + 9, cz: sz + 8.2, sx: 20, sy: 4, sz: 0.4,
                         color: Col(hex: 0x2E7D4F))
                data.addCollider(Collider(x: sx, z: sz, hx: 17, hz: 8, yaw: 0))
            }
            // street lamps around the centre
            for i in 0..<10 {
                let a = Float(i) / 10 * 2 * Float.pi
                let lx = city.x + cos(a) * city.radius * 0.45
                let lz = city.z + sin(a) * city.radius * 0.45
                mesh.cylinder(cx: lx, baseY: data.landY, cz: lz, radius: 0.28,
                              height: 9, color: Col(hex: 0x555C63), seg: 5)
                mesh.sphere(cx: lx, cy: data.landY + 9.4, cz: lz, rx: 0.9, ry: 0.9, rz: 0.9,
                            color: Col(hex: 0xFFF2B0), seg: 6, rings: 4)
            }
        }
    }

    // MARK: Landmark helpers

    func castle(x: Float, z: Float, scale: Float, wall: Col, roof: Col) {
        let y = data.landY
        mesh.box(cx: x, cy: y + 4 * scale, cz: z, sx: 44 * scale, sy: 8 * scale, sz: 44 * scale,
                 color: Col(hex: 0x8A8D90))
        mesh.box(cx: x, cy: y + 11 * scale, cz: z, sx: 32 * scale, sy: 7 * scale, sz: 32 * scale,
                 color: wall)
        mesh.cone(cx: x, baseY: y + 14.5 * scale, cz: z, radius: 27 * scale, height: 7 * scale,
                  color: roof, seg: 4, yaw: Float.pi / 4)
        mesh.box(cx: x, cy: y + 19 * scale, cz: z, sx: 22 * scale, sy: 6 * scale, sz: 22 * scale,
                 color: wall)
        mesh.cone(cx: x, baseY: y + 22 * scale, cz: z, radius: 19 * scale, height: 6 * scale,
                  color: roof, seg: 4, yaw: Float.pi / 4)
        mesh.box(cx: x, cy: y + 26 * scale, cz: z, sx: 14 * scale, sy: 5 * scale, sz: 14 * scale,
                 color: wall)
        mesh.cone(cx: x, baseY: y + 28.5 * scale, cz: z, radius: 13 * scale, height: 6 * scale,
                  color: roof, seg: 4, yaw: Float.pi / 4)
        mesh.sphere(cx: x - 6 * scale, cy: y + 35 * scale, cz: z, rx: 1.6 * scale,
                    ry: 2.2 * scale, rz: 1.6 * scale, color: Col(hex: 0xE8B93C), seg: 6, rings: 4)
        mesh.sphere(cx: x + 6 * scale, cy: y + 35 * scale, cz: z, rx: 1.6 * scale,
                    ry: 2.2 * scale, rz: 1.6 * scale, color: Col(hex: 0xE8B93C), seg: 6, rings: 4)
        data.addCollider(Collider(x: x, z: z, hx: 22 * scale, hz: 22 * scale, yaw: 0))
    }

    func latticeTower(x: Float, z: Float, height: Float, color: Col, white: Col?) {
        let y = data.landY
        let baseR: Float = height * 0.16
        let topR: Float = height * 0.035
        let levels = 6
        for corner in 0..<4 {
            let a = Float(corner) / 4 * 2 * Float.pi + Float.pi / 4
            var prev = SCNVector3(x + cos(a) * baseR, y, z + sin(a) * baseR)
            for lv in 1...levels {
                let t = Float(lv) / Float(levels)
                let r = lerpf(baseR, topR, pow(t, 0.8))
                let p = SCNVector3(x + cos(a) * r, y + height * 0.82 * t, z + sin(a) * r)
                let col = (white != nil && lv % 2 == 0) ? white! : color
                mesh.beam(prev, p, height * 0.012, col)
                prev = p
            }
        }
        for lv in 1...levels {
            let t = Float(lv) / Float(levels)
            let r = lerpf(baseR, topR, pow(t, 0.8))
            let yy = y + height * 0.82 * t
            for corner in 0..<4 {
                let a1 = Float(corner) / 4 * 2 * Float.pi + Float.pi / 4
                let a2 = Float(corner + 1) / 4 * 2 * Float.pi + Float.pi / 4
                mesh.beam(SCNVector3(x + cos(a1) * r, yy, z + sin(a1) * r),
                          SCNVector3(x + cos(a2) * r, yy, z + sin(a2) * r),
                          height * 0.008, color)
            }
        }
        // deck + antenna
        mesh.box(cx: x, cy: y + height * 0.55, cz: z, sx: baseR * 0.95, sy: height * 0.07,
                 sz: baseR * 0.95, color: color)
        mesh.cylinder(cx: x, baseY: y + height * 0.82, cz: z, radius: height * 0.012,
                      height: height * 0.2, color: color, seg: 6)
        data.addCollider(Collider(x: x, z: z, hx: baseR * 0.8, hz: baseR * 0.8, yaw: 0))
    }

    func pagoda(x: Float, z: Float, scale: Float) {
        let y = data.landY
        var w: Float = 16 * scale
        var yy = y
        for tier in 0..<5 {
            mesh.box(cx: x, cy: yy + 3.2 * scale, cz: z, sx: w, sy: 6.4 * scale, sz: w,
                     color: Col(hex: 0x8A4B32))
            mesh.cone(cx: x, baseY: yy + 6.4 * scale, cz: z, radius: w * 0.85,
                      height: 3.4 * scale, color: Col(hex: 0x3A3F45), seg: 4, yaw: Float.pi / 4)
            yy += 8.6 * scale
            w *= 0.82
        }
        mesh.cylinder(cx: x, baseY: yy, cz: z, radius: 0.5 * scale, height: 9 * scale,
                      color: Col(hex: 0xC9A227), seg: 5)
        data.addCollider(Collider(x: x, z: z, hx: 9 * scale, hz: 9 * scale, yaw: 0))
    }

    func torii(x: Float, z: Float, scale: Float, yaw: Float) {
        let y = data.landY
        let red = Col(hex: 0xD63A22)
        let cs = cos(yaw), sn = sin(yaw)
        func pt(_ lx: Float, _ ly: Float, _ lz: Float) -> SCNVector3 {
            SCNVector3(x + lx * cs + lz * sn, y + ly, z - lx * sn + lz * cs)
        }
        for side: Float in [-1, 1] {
            mesh.beam(pt(side * 9 * scale, 0, 0), pt(side * 8 * scale, 17 * scale, 0),
                      1.3 * scale, red)
        }
        mesh.beam(pt(-13 * scale, 18.5 * scale, 0), pt(13 * scale, 18.5 * scale, 0),
                  1.5 * scale, red)
        mesh.beam(pt(-10 * scale, 14.5 * scale, 0), pt(10 * scale, 14.5 * scale, 0),
                  1.1 * scale, red)
        mesh.beam(pt(0, 14.5 * scale, 0), pt(0, 18.5 * scale, 0), 1.0 * scale, red)
    }

    func ferrisWheel(x: Float, z: Float, radius: Float, color: Col) {
        let cy = data.landY + radius + 6
        let seg = 18
        for i in 0..<seg {
            let a1 = Float(i) / Float(seg) * 2 * Float.pi
            let a2 = Float(i + 1) / Float(seg) * 2 * Float.pi
            let p1 = SCNVector3(x + cos(a1) * radius, cy + sin(a1) * radius, z)
            let p2 = SCNVector3(x + cos(a2) * radius, cy + sin(a2) * radius, z)
            mesh.beam(p1, p2, 0.55, color)
            if i % 2 == 0 {
                mesh.beam(SCNVector3(x, cy, z), p1, 0.3, color.scaled(0.9))
                mesh.box(cx: p1.x, cy: p1.y - 2.4, cz: z, sx: 3.4, sy: 3.4, sz: 3.4,
                         color: Col(hex: 0xF2F5F8))
            }
        }
        mesh.beam(SCNVector3(x - radius * 0.45, data.landY, z), SCNVector3(x, cy, z), 0.8, color)
        mesh.beam(SCNVector3(x + radius * 0.45, data.landY, z), SCNVector3(x, cy, z), 0.8, color)
        data.addCollider(Collider(x: x, z: z, hx: radius * 0.5, hz: 3, yaw: 0))
    }

    func buildLandmarks() {
        let tokyo = CITIES[cityIndex("東京")]
        let tx = tokyo.x, tz = tokyo.z
        let y = data.landY

        // ---- Tokyo Station (Marunouchi red-brick building) ----
        let sx = tx + 36, sz = tz
        let brick = Col(hex: 0x9E4A38)
        let cream = Col(hex: 0xEFE6D2)
        let domeCol = Col(hex: 0x4A5D5A)
        mesh.box(cx: sx, cy: y + 8.5, cz: sz, sx: 20, sy: 17, sz: 98, color: brick, roof: Col(hex: 0x5A4638))
        for bandY: Float in [4.5, 10.5, 15.5] {
            mesh.box(cx: sx, cy: y + bandY, cz: sz, sx: 20.8, sy: 1.3, sz: 98.8, color: cream)
        }
        // windows on the west facade
        let win = Col(hex: 0xCFE6F2)
        var wz = sz - 44
        while wz <= sz + 44 {
            for wy: Float in [7, 12.5] {
                mesh.box(cx: sx - 10.2, cy: y + wy, cz: wz, sx: 0.4, sy: 3.4, sz: 2.6, color: win)
            }
            wz += 6.5
        }
        // twin domes + centre gable
        for dz: Float in [-36, 36] {
            mesh.cylinder(cx: sx, baseY: y + 17, cz: sz + dz, radius: 10.5, height: 5,
                          color: brick, seg: 12)
            mesh.sphere(cx: sx, cy: y + 22, cz: sz + dz, rx: 10.5, ry: 8.5, rz: 10.5,
                        color: domeCol, seg: 12, rings: 6)
            mesh.cylinder(cx: sx, baseY: y + 29.5, cz: sz + dz, radius: 0.7, height: 5,
                          color: Col(hex: 0xC9A227), seg: 5)
        }
        mesh.cone(cx: sx, baseY: y + 17, cz: sz, radius: 15, height: 9, color: domeCol,
                  seg: 4, yaw: Float.pi / 4)
        mesh.box(cx: sx - 11.5, cy: y + 3.5, cz: sz, sx: 3, sy: 7, sz: 16, color: cream)
        data.addCollider(Collider(x: sx, z: sz, hx: 10.5, hz: 49, yaw: 0))
        // station plaza + lawns + avenue (start line)
        mesh.box(cx: sx - 30, cy: y + 0.18, cz: sz, sx: 42, sy: 0.36, sz: 104,
                 color: Col(hex: 0xCFC8B8))
        for dz: Float in [-34, 0, 34] {
            mesh.box(cx: sx - 30, cy: y + 0.42, cz: sz + dz, sx: 30, sy: 0.3, sz: 20,
                     color: Col(hex: 0x5FA85A))
        }
        let avenueX = tx - 20
        mesh.quad(SCNVector3(avenueX - 8, 2.26, tz - 125), SCNVector3(avenueX - 8, 2.26, tz + 125),
                  SCNVector3(avenueX + 8, 2.26, tz + 125), SCNVector3(avenueX + 8, 2.26, tz - 125),
                  Col(hex: 0x33383E))
        var dashZ = tz - 120
        while dashZ < tz + 120 {
            mesh.box(cx: avenueX, cy: 2.32, cz: dashZ, sx: 0.9, sy: 0.08, sz: 5,
                     color: Col(hex: 0xFFD94D))
            dashZ += 11
        }
        // sakura + lamps along the plaza
        var pz = sz - 48
        while pz <= sz + 48 {
            for px in [sx - 48, sx - 13] {
                mesh.cylinder(cx: px, baseY: y, cz: pz, radius: 0.35, height: 5,
                              color: Col(hex: 0x5A4632), seg: 5)
                mesh.sphere(cx: px, cy: y + 7.2, cz: pz, rx: 3.4, ry: 2.8, rz: 3.4,
                            color: Col(hex: 0xF6B8CC), seg: 8, rings: 5)
            }
            pz += 12
        }
        // ---- Imperial Palace grounds (west) ----
        let palaceX = tx - 105, palaceZ = tz - 10
        mesh.box(cx: palaceX, cy: y + 0.3, cz: palaceZ, sx: 128, sy: 0.6, sz: 112,
                 color: Col(hex: 0x4E8F4A))
        mesh.box(cx: palaceX, cy: y + 0.16, cz: palaceZ - 60, sx: 140, sy: 0.32, sz: 9,
                 color: Col(hex: 0x3E7FA8))
        mesh.box(cx: palaceX, cy: y + 0.16, cz: palaceZ + 60, sx: 140, sy: 0.32, sz: 9,
                 color: Col(hex: 0x3E7FA8))
        mesh.box(cx: palaceX - 68, cy: y + 0.16, cz: palaceZ, sx: 9, sy: 0.32, sz: 112,
                 color: Col(hex: 0x3E7FA8))
        mesh.box(cx: palaceX + 68, cy: y + 0.16, cz: palaceZ, sx: 9, sy: 0.32, sz: 112,
                 color: Col(hex: 0x3E7FA8))
        castle(x: palaceX - 18, z: palaceZ - 14, scale: 0.85,
               wall: Col(hex: 0xF4F1E8), roof: Col(hex: 0x3E6B5A))
        var prng = RNG(99)
        for _ in 0..<46 {
            let px = palaceX + prng.range(-56, 56), pzz = palaceZ + prng.range(-48, 48)
            mesh.cylinder(cx: px, baseY: y, cz: pzz, radius: 0.4, height: 4.5,
                          color: Col(hex: 0x5A4632), seg: 5)
            mesh.cone(cx: px, baseY: y + 4, cz: pzz, radius: 4.2, height: 8,
                      color: Col(hex: 0x2F7A3E), seg: 7)
        }
        // ---- Tokyo Tower / Skytree ----
        latticeTower(x: tx - 58, z: tz + 118, height: 96,
                     color: Col(hex: 0xE8502A), white: Col(hex: 0xF6F2EA))
        let skyX = tx + 92, skyZ = tz - 96
        mesh.cylinder(cx: skyX, baseY: y, cz: skyZ, radius: 13, height: 118,
                      color: Col(hex: 0xC7D6E2), seg: 12, topRadius: 4.5)
        mesh.cylinder(cx: skyX, baseY: y + 74, cz: skyZ, radius: 8.5, height: 10,
                      color: Col(hex: 0x8FB6CC), seg: 12)
        mesh.cylinder(cx: skyX, baseY: y + 100, cz: skyZ, radius: 6.2, height: 8,
                      color: Col(hex: 0x8FB6CC), seg: 12)
        mesh.cylinder(cx: skyX, baseY: y + 118, cz: skyZ, radius: 1.1, height: 42,
                      color: Col(hex: 0xDCE8F0), seg: 6)
        data.addCollider(Collider(x: skyX, z: skyZ, hx: 12, hz: 12, yaw: 0))
        // ---- Rainbow Bridge to Odaiba ----
        let rbA = (x: tx + 52, z: tz + 102)
        let rbB = (x: tx + 150, z: tz + 175)
        var rbRoad = Road()
        let rbSteps = 14
        for i in 0...rbSteps {
            let t = Float(i) / Float(rbSteps)
            rbRoad.samples.append(RoadSample(
                x: lerpf(rbA.x, rbB.x, t), z: lerpf(rbA.z, rbB.z, t),
                y: y + 0.25 + sin(t * Float.pi) * 17))
        }
        rbRoad.cum = [0]
        for i in 1..<rbRoad.samples.count {
            rbRoad.length += dist2(rbRoad.samples[i - 1].x, rbRoad.samples[i - 1].z,
                                   rbRoad.samples[i].x, rbRoad.samples[i].z)
            rbRoad.cum.append(rbRoad.length)
        }
        data.roads.append(rbRoad)
        drawRoad(rbRoad, width: 12, color: Col(hex: 0xE8EDF2),
                 edgeColor: Col(hex: 0xB9C6D4), dashColor: Col(hex: 0x5A6470))
        for t: Float in [0.32, 0.68] {
            let px = lerpf(rbA.x, rbB.x, t), pzz = lerpf(rbA.z, rbB.z, t)
            let deckY = y + 0.25 + sin(t * Float.pi) * 17
            for side: Float in [-7, 7] {
                mesh.box(cx: px + side * 0.6, cy: deckY + 13, cz: pzz - side * 0.8,
                         sx: 2.4, sy: 42, sz: 2.4, color: Col(hex: 0xF2F5F8))
            }
            for k in -3...3 where k != 0 {
                let tt = t + Float(k) * 0.055
                if tt < 0.02 || tt > 0.98 { continue }
                let qx = lerpf(rbA.x, rbB.x, tt), qz = lerpf(rbA.z, rbB.z, tt)
                let qy = y + 0.4 + sin(tt * Float.pi) * 17
                mesh.beam(SCNVector3(px, deckY + 33, pzz), SCNVector3(qx, qy, qz),
                          0.28, Col(hex: 0xDCE8F0))
            }
        }
        // Odaiba: sphere building + ferris wheel
        mesh.cylinder(cx: rbB.x, baseY: 0, cz: rbB.z, radius: 56, height: y + 0.12,
                      color: Col(hex: 0x9AA0A3), seg: 22)
        mesh.box(cx: rbB.x - 18, cy: y + 9, cz: rbB.z - 8, sx: 34, sy: 18, sz: 18,
                 color: Col(hex: 0xC9D4DE))
        mesh.sphere(cx: rbB.x - 18, cy: y + 24, cz: rbB.z - 8, rx: 9, ry: 9, rz: 9,
                    color: Col(hex: 0xB9CBD8), seg: 12, rings: 8)
        data.addCollider(Collider(x: rbB.x - 18, z: rbB.z - 8, hx: 17, hz: 9, yaw: 0))
        ferrisWheel(x: rbB.x + 26, z: rbB.z + 16, radius: 24, color: Col(hex: 0xE86A9A))

        // ---- Other cities ----
        func at(_ name: String, _ dx: Float, _ dz: Float) -> (x: Float, z: Float) {
            let c = CITIES[cityIndex(name)]
            return (c.x + dx, c.z + dz)
        }
        var p = at("札幌", 0, -34)
        latticeTower(x: p.x, z: p.z, height: 68, color: Col(hex: 0xD64533), white: nil)
        let sapporo = CITIES[cityIndex("札幌")]
        mesh.box(cx: sapporo.x, cy: y + 0.25, cz: sapporo.z + 8, sx: 150, sy: 0.5, sz: 22,
                 color: Col(hex: 0x5FA85A))   // Odori park
        p = at("函館", -30, 26)
        mesh.cylinder(cx: p.x, baseY: y, cz: p.z, radius: 26, height: 1.2,
                      color: Col(hex: 0x6FB45E), seg: 5)
        latticeTower(x: p.x + 44, z: p.z - 30, height: 52, color: Col(hex: 0x8A97A5), white: nil)
        p = at("仙台", -46, -20)
        mesh.cone(cx: p.x, baseY: y, cz: p.z, radius: 30, height: 20,
                  color: Col(hex: 0x4E8F4A), seg: 9)
        mesh.box(cx: p.x, cy: y + 27, cz: p.z, sx: 4, sy: 14, sz: 4, color: Col(hex: 0x7A8B99))
        mesh.beam(SCNVector3(p.x, y + 32, p.z), SCNVector3(p.x + 11, y + 36, p.z), 1.1,
                  Col(hex: 0x7A8B99))
        p = at("新潟", 30, -36)
        mesh.cylinder(cx: p.x, baseY: y, cz: p.z, radius: 5, height: 62,
                      color: Col(hex: 0xC9D4DE), seg: 8)
        mesh.sphere(cx: p.x, cy: y + 66, cz: p.z, rx: 8, ry: 5, rz: 8,
                    color: Col(hex: 0x8FB6CC), seg: 10, rings: 6)
        data.addCollider(Collider(x: p.x, z: p.z, hx: 6, hz: 6, yaw: 0))
        p = at("金沢", -34, -28)
        castle(x: p.x, z: p.z, scale: 0.9, wall: Col(hex: 0xF4F1E8), roof: Col(hex: 0x5A6470))
        p = at("長野", 34, -30)
        pagoda(x: p.x, z: p.z, scale: 1.0)
        p = at("横浜", -26, -30)
        mesh.box(cx: p.x, cy: y + 55, cz: p.z, sx: 24, sy: 110, sz: 24,
                 color: Col(hex: 0xB9CBD8), roof: Col(hex: 0x8FB6CC))
        data.addCollider(Collider(x: p.x, z: p.z, hx: 12, hz: 12, yaw: 0))
        p = at("横浜", 38, 34)
        ferrisWheel(x: p.x, z: p.z, radius: 27, color: Col(hex: 0x3E9BD6))
        p = at("静岡", -36, -26)
        castle(x: p.x, z: p.z, scale: 0.75, wall: Col(hex: 0xF4F1E8), roof: Col(hex: 0x3E4A56))
        p = at("名古屋", -40, -34)
        castle(x: p.x, z: p.z, scale: 1.05, wall: Col(hex: 0xF4F1E8), roof: Col(hex: 0x2F7A5E))
        p = at("京都", 42, -30)
        pagoda(x: p.x, z: p.z, scale: 1.15)
        p = at("京都", -48, 34)
        torii(x: p.x, z: p.z, scale: 1.5, yaw: 0.4)
        mesh.box(cx: p.x, cy: y + 5, cz: p.z + 26, sx: 40, sy: 10, sz: 20,
                 color: Col(hex: 0xEFE6D2), roof: Col(hex: 0x3A3F45))
        data.addCollider(Collider(x: p.x, z: p.z + 26, hx: 20, hz: 10, yaw: 0))
        p = at("大阪", -44, -38)
        castle(x: p.x, z: p.z, scale: 1.1, wall: Col(hex: 0xF4F1E8), roof: Col(hex: 0x2F7A5E))
        p = at("大阪", 44, 40)
        latticeTower(x: p.x, z: p.z, height: 62, color: Col(hex: 0x9AA3AC), white: nil)
        p = at("神戸", 6, 52)
        mesh.cylinder(cx: p.x, baseY: y, cz: p.z, radius: 7, height: 58,
                      color: Col(hex: 0xD64533), seg: 10, topRadius: 4)
        mesh.cylinder(cx: p.x, baseY: y + 20, cz: p.z, radius: 4.2, height: 20,
                      color: Col(hex: 0xE86A4A), seg: 10, topRadius: 6.4)
        data.addCollider(Collider(x: p.x, z: p.z, hx: 7, hz: 7, yaw: 0))
        p = at("広島", -30, 18)
        mesh.box(cx: p.x, cy: y + 9, cz: p.z, sx: 22, sy: 18, sz: 16,
                 color: Col(hex: 0xB8A894))
        mesh.sphere(cx: p.x, cy: y + 20, cz: p.z, rx: 7, ry: 6, rz: 7,
                    color: Col(hex: 0x6E7B6A), seg: 10, rings: 6)
        data.addCollider(Collider(x: p.x, z: p.z, hx: 11, hz: 8, yaw: 0))
        p = at("広島", -58, 86)
        torii(x: p.x, z: p.z, scale: 1.7, yaw: 0)
        p = at("高松", -34, -26)
        castle(x: p.x, z: p.z, scale: 0.7, wall: Col(hex: 0xF4F1E8), roof: Col(hex: 0x3E4A56))
        p = at("松山", -36, -30)
        mesh.cone(cx: p.x, baseY: y, cz: p.z, radius: 34, height: 18,
                  color: Col(hex: 0x4E8F4A), seg: 9)
        castle(x: p.x, z: p.z, scale: 0.7, wall: Col(hex: 0xF4F1E8), roof: Col(hex: 0x2B2F36))
        p = at("高知", -32, -26)
        castle(x: p.x, z: p.z, scale: 0.72, wall: Col(hex: 0xF4F1E8), roof: Col(hex: 0x2B2F36))
        p = at("福岡", -52, 44)
        mesh.cylinder(cx: p.x, baseY: y, cz: p.z, radius: 6, height: 74,
                      color: Col(hex: 0x9FC6DE), seg: 3, topRadius: 2.5)
        data.addCollider(Collider(x: p.x, z: p.z, hx: 6, hz: 6, yaw: 0))
        p = at("福岡", 46, 30)
        mesh.sphere(cx: p.x, cy: y + 2, cz: p.z, rx: 30, ry: 17, rz: 30,
                    color: Col(hex: 0xD8DEE6), seg: 14, rings: 7)
        data.addCollider(Collider(x: p.x, z: p.z, hx: 27, hz: 27, yaw: 0))
        p = at("長崎", -36, -24)
        mesh.box(cx: p.x, cy: y + 10, cz: p.z, sx: 30, sy: 20, sz: 18,
                 color: Col(hex: 0xF6F2EA), roof: Col(hex: 0x5A6470))
        for dx: Float in [-11, 11] {
            mesh.box(cx: p.x + dx, cy: y + 19, cz: p.z - 6, sx: 7, sy: 38, sz: 7,
                     color: Col(hex: 0xF6F2EA))
            mesh.cone(cx: p.x + dx, baseY: y + 38, cz: p.z - 6, radius: 6, height: 11,
                      color: Col(hex: 0x3E6B5A), seg: 4, yaw: Float.pi / 4)
        }
        data.addCollider(Collider(x: p.x, z: p.z, hx: 15, hz: 9, yaw: 0))
        p = at("熊本", -40, -32)
        castle(x: p.x, z: p.z, scale: 1.0, wall: Col(hex: 0x2B2F36), roof: Col(hex: 0x1E2126))
        // Sakurajima volcano across the bay from Kagoshima
        p = at("鹿児島", 92, 10)
        mesh.cone(cx: p.x, baseY: 0, cz: p.z, radius: 62, height: 58,
                  color: Col(hex: 0x6E6258), seg: 11, capColor: Col(hex: 0x8A7D6E), capFrac: 0.25)
        mesh.sphere(cx: p.x + 8, cy: 68, cz: p.z, rx: 17, ry: 9, rz: 17,
                    color: Col(hex: 0xE8E8E8), seg: 9, rings: 5)
        mesh.sphere(cx: p.x + 26, cy: 78, cz: p.z - 6, rx: 23, ry: 11, rz: 23,
                    color: Col(hex: 0xF2F2F2), seg: 9, rings: 5)
        data.mountainCircles.append((p.x, p.z, 40))
        p = at("那覇", 40, -34)
        mesh.box(cx: p.x, cy: y + 4, cz: p.z, sx: 52, sy: 8, sz: 40, color: Col(hex: 0xC9BFA8))
        mesh.box(cx: p.x, cy: y + 12, cz: p.z, sx: 34, sy: 9, sz: 20,
                 color: Col(hex: 0xC23B2A), roof: Col(hex: 0xA8321F))
        mesh.cone(cx: p.x, baseY: y + 16.5, cz: p.z, radius: 24, height: 8,
                  color: Col(hex: 0xA8321F), seg: 4, yaw: Float.pi / 4)
        data.addCollider(Collider(x: p.x, z: p.z, hx: 26, hz: 20, yaw: 0))
        // Mt. Fuji
        let fuji = ll(138.73, 35.36)
        mesh.cone(cx: fuji.x, baseY: y, cz: fuji.z, radius: 118, height: 104,
                  color: Col(hex: 0x5A7FA6), seg: 14,
                  capColor: Col(hex: 0xFFFFFF), capFrac: 0.34)
        data.mountainCircles.append((fuji.x, fuji.z, 74))
    }

    func buildNature() {
        var r = RNG(31337)
        // mountain spine + hills
        let peaks: [(Float, Float, Float, Float)] = [
            // lon, lat, height, radius
            (142.2, 43.4, 62, 70), (141.0, 42.8, 48, 55), (143.9, 43.6, 55, 62),
            (140.9, 40.6, 58, 60), (140.6, 39.8, 66, 66), (140.2, 38.2, 60, 62),
            (139.9, 37.2, 70, 68), (137.65, 36.35, 92, 88), (138.0, 36.1, 84, 80),
            (138.55, 35.95, 72, 70), (137.9, 35.4, 58, 62), (136.4, 35.6, 52, 58),
            (135.9, 34.9, 46, 52), (134.4, 35.2, 50, 56), (133.2, 35.3, 48, 54),
            (132.2, 34.9, 44, 50), (131.2, 34.3, 42, 48), (133.4, 33.8, 52, 56),
            (132.9, 33.6, 48, 52), (131.1, 33.1, 54, 58), (130.9, 32.5, 50, 54),
            (130.9, 31.9, 44, 50), (140.3, 36.9, 46, 50), (139.3, 36.8, 56, 60),
        ]
        for (lon, lat, h, rad) in peaks {
            let p = ll(lon, lat)
            let snowy = h > 68
            mesh.cone(cx: p.x, baseY: data.landY, cz: p.z, radius: rad, height: h,
                      color: Col(hex: 0x4A7A52), seg: 9,
                      capColor: snowy ? Col(hex: 0xFFFFFF) : nil, capFrac: snowy ? 0.3 : 0)
            data.mountainCircles.append((p.x, p.z, rad * 0.62))
        }
        var hills = 0, tries = 0
        while hills < 240 && tries < 4000 {
            tries += 1
            let x = r.range(-1650, 1650), z = r.range(-1950, 2350)
            if !isLand(x, z) { continue }
            var bad = false
            for c in CITIES where dist2(x, z, c.x, c.z) < c.radius + 46 { bad = true; break }
            if bad { continue }
            let h = r.range(11, 34), rad = r.range(24, 52)
            mesh.cone(cx: x, baseY: data.landY, cz: z, radius: rad, height: h,
                      color: Col(hex: 0x55854E).scaled(r.range(0.85, 1.1)), seg: 8)
            hills += 1
        }
        // trees
        var trees = 0
        tries = 0
        let greens = [Col(hex: 0x2F7A3E), Col(hex: 0x3E8A42), Col(hex: 0x57A047),
                      Col(hex: 0x2E6B46)]
        while trees < 1700 && tries < 9000 {
            tries += 1
            let x = r.range(-1700, 1700), z = r.range(-2000, 2400)
            if !isLand(x, z) { continue }
            var bad = false
            for c in CITIES where dist2(x, z, c.x, c.z) < c.radius * 0.9 { bad = true; break }
            if bad || excluded(x, z) { continue }
            let s = r.range(0.8, 1.5)
            mesh.cylinder(cx: x, baseY: data.landY, cz: z, radius: 0.4 * s, height: 3.4 * s,
                          color: Col(hex: 0x5A4632), seg: 5)
            mesh.cone(cx: x, baseY: data.landY + 3 * s, cz: z, radius: 3.6 * s,
                      height: 8.5 * s,
                      color: greens[Int(r.next() * Float(greens.count)) % greens.count],
                      seg: 7)
            trees += 1
        }
        // sakura in parks
        for name in ["東京", "大阪", "京都", "名古屋", "福岡"] {
            let c = CITIES[cityIndex(name)]
            for _ in 0..<26 {
                let a = r.range(0, 2 * Float.pi)
                let rad = c.radius * r.range(0.35, 0.9)
                let x = c.x + cos(a) * rad, z = c.z + sin(a) * rad
                if excluded(x, z) { continue }
                mesh.cylinder(cx: x, baseY: data.landY, cz: z, radius: 0.35, height: 4,
                              color: Col(hex: 0x5A4632), seg: 5)
                mesh.sphere(cx: x, cy: data.landY + 6.4, cz: z, rx: 3.2, ry: 2.6, rz: 3.2,
                            color: Col(hex: 0xF6B8CC), seg: 7, rings: 5)
            }
        }
    }
}

func buildClouds() -> SCNNode {
    let mesh = MeshBuilder()
    var r = RNG(555)
    for _ in 0..<48 {
        let x = r.range(-2100, 2100), z = r.range(-2400, 2800)
        let y = r.range(165, 255)
        let s = r.range(26, 64)
        mesh.sphere(cx: x, cy: y, cz: z, rx: s, ry: s * 0.32, rz: s * 0.62,
                    color: Col(hex: 0xFFFFFF), seg: 9, rings: 5)
        mesh.sphere(cx: x + s * 0.55, cy: y + 4, cz: z + 6, rx: s * 0.62, ry: s * 0.28,
                    rz: s * 0.5, color: Col(hex: 0xF4F9FC), seg: 9, rings: 5)
    }
    let node = mesh.node()
    node.geometry?.materials.first?.lightingModel = .constant
    return node
}
