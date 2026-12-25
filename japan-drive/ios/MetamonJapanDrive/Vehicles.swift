import UIKit
import SceneKit

/// Low-poly car built facing -z (front at -z), origin at ground centre.
func carGeometry(body: Col, accent: Col, sporty: Bool, wheels: Bool = true) -> SCNGeometry {
    let m = MeshBuilder()
    let dark = Col(hex: 0x1E2228)
    let glass = Col(hex: 0x22384A)
    // lower body + nose + cabin
    m.box(cx: 0, cy: 0.62, cz: 0, sx: 2.0, sy: 0.62, sz: 4.7, color: body)
    m.box(cx: 0, cy: 0.52, cz: -2.15, sx: 1.9, sy: 0.42, sz: 0.9, color: body.scaled(0.96))
    m.box(cx: 0, cy: 1.12, cz: sporty ? 0.35 : 0.05, sx: 1.72, sy: 0.55,
          sz: sporty ? 2.0 : 2.4, color: glass, roof: body)
    // stripe / spoiler / lights / grille
    m.box(cx: 0, cy: 0.95, cz: -0.6, sx: 0.55, sy: 0.1, sz: 3.4, color: accent)
    if sporty {
        m.box(cx: 0, cy: 1.28, cz: 2.25, sx: 2.05, sy: 0.12, sz: 0.55, color: dark)
        m.box(cx: -0.8, cy: 1.05, cz: 2.25, sx: 0.14, sy: 0.4, sz: 0.4, color: dark)
        m.box(cx: 0.8, cy: 1.05, cz: 2.25, sx: 0.14, sy: 0.4, sz: 0.4, color: dark)
    }
    for side: Float in [-0.68, 0.68] {
        m.box(cx: side, cy: 0.62, cz: -2.62, sx: 0.52, sy: 0.22, sz: 0.08,
              color: Col(hex: 0xFFF2B0))
        m.box(cx: side, cy: 0.72, cz: 2.37, sx: 0.55, sy: 0.2, sz: 0.08,
              color: Col(hex: 0xE83A2E))
    }
    m.box(cx: 0, cy: 0.42, cz: -2.62, sx: 1.1, sy: 0.3, sz: 0.08, color: dark)
    // wheels (static boxes for traffic; player gets separate spinning wheels)
    for wx: Float in (wheels ? [Float(-0.95), Float(0.95)] : [Float]()) {
        for wz: Float in [-1.55, 1.55] {
            m.box(cx: wx, cy: 0.44, cz: wz, sx: 0.36, sy: 0.88, sz: 0.88, color: dark)
            m.box(cx: wx, cy: 0.44, cz: wz, sx: 0.4, sy: 0.42, sz: 0.42,
                  color: Col(hex: 0xC9D4DE))
        }
    }
    return m.geometry()
}

func wheelGeometry() -> SCNGeometry {
    // Wheel with axle along x, origin at centre, so node.rotation.x spins it.
    let m = MeshBuilder()
    let seg = 14
    let tire = Col(hex: 0x1A1D21)
    let hub = Col(hex: 0xC9D4DE)
    for i in 0..<seg {
        let a1 = Float(i) / Float(seg) * 2 * Float.pi
        let a2 = Float(i + 1) / Float(seg) * 2 * Float.pi
        func pt(_ x: Float, _ a: Float, _ r: Float) -> SCNVector3 {
            SCNVector3(x, cos(a) * r, sin(a) * r)
        }
        m.quad(pt(-0.19, a1, 0.45), pt(0.19, a1, 0.45), pt(0.19, a2, 0.45),
               pt(-0.19, a2, 0.45), tire)
        for side: Float in [-0.2, 0.2] {
            m.quad(pt(side, a1, 0.45), pt(side, a2, 0.45), pt(side, a2, 0.23),
                   pt(side, a1, 0.23), hub.scaled(0.85))
            m.tri(SCNVector3(side, 0, 0), pt(side, a2, 0.23), pt(side, a1, 0.23), hub)
        }
    }
    // spokes marker so spin is visible
    m.box(cx: 0, cy: 0.3, cz: 0, sx: 0.42, sy: 0.16, sz: 0.16, color: Col(hex: 0xE8B93C))
    return m.geometry()
}

func blobShadow(radius: Float) -> SCNNode {
    let geo = SCNPlane(width: CGFloat(radius * 2), height: CGFloat(radius * 2.6))
    let mat = SCNMaterial()
    mat.diffuse.contents = UIColor.black.withAlphaComponent(0.32)
    mat.lightingModel = .constant
    mat.isDoubleSided = true
    geo.materials = [mat]
    let node = SCNNode(geometry: geo)
    node.eulerAngles.x = -Float.pi / 2
    node.position.y = 0.06
    node.renderingOrder = 1
    return node
}

final class TrafficCar {
    let node: SCNNode
    let roadIndex: Int
    var dist: Float
    var speed: Float
    var dir: Float = 1
    init(node: SCNNode, roadIndex: Int, dist: Float, speed: Float) {
        self.node = node
        self.roadIndex = roadIndex
        self.dist = dist
        self.speed = speed
    }
}

func makeTraffic(roads: [Road], count: Int) -> [TrafficCar] {
    let colors: [(Col, Col)] = [
        (Col(hex: 0xE8E8EC), Col(hex: 0x3E6B8A)), (Col(hex: 0xD64533), Col(hex: 0xF2F2F2)),
        (Col(hex: 0x2E6BD6), Col(hex: 0xF2F2F2)), (Col(hex: 0xF2C230), Col(hex: 0x33383E)),
        (Col(hex: 0x3FA65A), Col(hex: 0xF2F2F2)), (Col(hex: 0xF08A2E), Col(hex: 0x33383E)),
        (Col(hex: 0x8A5AD6), Col(hex: 0xF2F2F2)), (Col(hex: 0x33383E), Col(hex: 0xC9D4DE)),
    ]
    let geos = colors.map { carGeometry(body: $0.0, accent: $0.1, sporty: false) }
    var rng = RNG(2026)
    var cars: [TrafficCar] = []
    let usable = roads.indices.filter { roads[$0].length > 220 }
    guard !usable.isEmpty else { return cars }
    for i in 0..<count {
        let ri = usable[Int(rng.next() * Float(usable.count)) % usable.count]
        let node = SCNNode(geometry: geos[i % geos.count])
        node.addChildNode(blobShadow(radius: 1.5))
        let car = TrafficCar(node: node, roadIndex: ri,
                             dist: rng.next() * roads[ri].length,
                             speed: rng.range(17, 29))
        car.dir = rng.next() < 0.5 ? 1 : -1
        cars.append(car)
    }
    return cars
}

/// Position/heading on a road at arc distance d, offset to the left lane
/// (Japan drives on the left).
func roadPose(_ road: Road, _ d: Float, dir: Float) -> (x: Float, y: Float, z: Float, heading: Float) {
    let s = road.samples
    let dd = clampf(d, 0, road.length)
    var i = 0
    while i < road.cum.count - 2 && road.cum[i + 1] < dd { i += 1 }
    let segLen = max(0.001, road.cum[i + 1] - road.cum[i])
    let t = clampf((dd - road.cum[i]) / segLen, 0, 1)
    let a = s[i], b = s[i + 1]
    var dx = (b.x - a.x) * dir, dz = (b.z - a.z) * dir
    let len = max(0.001, (dx * dx + dz * dz).squareRoot())
    dx /= len; dz /= len
    // left of travel direction
    let lx = dz, lz = -dx
    let lane: Float = 2.6
    return (lerpf(a.x, b.x, t) + lx * lane,
            lerpf(a.y, b.y, t),
            lerpf(a.z, b.z, t) + lz * lane,
            atan2(dx, -dz))
}

final class Pedestrian {
    let node: SCNNode
    let cx: Float, cz: Float, radius: Float
    var angle: Float
    let speed: Float
    let phase: Float
    init(node: SCNNode, cx: Float, cz: Float, radius: Float, angle: Float, speed: Float) {
        self.node = node
        self.cx = cx; self.cz = cz; self.radius = radius
        self.angle = angle; self.speed = speed
        self.phase = angle * 3.7
    }
}

func makePedestrians() -> [Pedestrian] {
    let shirts = [0xE85A4A, 0x3E9BD6, 0xF2C230, 0x3FA65A, 0xF6B8CC, 0x8A5AD6, 0xF2F2F2]
    var geos: [SCNGeometry] = []
    for hex in shirts {
        let m = MeshBuilder()
        m.cylinder(cx: 0, baseY: 0.55, cz: 0, radius: 0.34, height: 0.95,
                   color: Col(hex: hex), seg: 7)
        m.box(cx: -0.16, cy: 0.3, cz: 0, sx: 0.2, sy: 0.6, sz: 0.22, color: Col(hex: 0x33383E))
        m.box(cx: 0.16, cy: 0.3, cz: 0, sx: 0.2, sy: 0.6, sz: 0.22, color: Col(hex: 0x46505C))
        m.sphere(cx: 0, cy: 1.82, cz: 0, rx: 0.3, ry: 0.34, rz: 0.3,
                 color: Col(hex: 0xF2C9A0), seg: 8, rings: 5)
        m.sphere(cx: 0, cy: 1.98, cz: 0, rx: 0.32, ry: 0.2, rz: 0.32,
                 color: Col(hex: 0x3A2E28), seg: 8, rings: 4)
        geos.append(m.geometry())
    }
    var rng = RNG(8080)
    var peds: [Pedestrian] = []
    let spots: [(String, Float, Float, Float)] = [
        // city, dx, dz, radius
        ("東京", -14, 0, 34), ("東京", -70, 30, 40), ("大阪", 0, 0, 44),
        ("京都", 0, 10, 40), ("名古屋", 0, 0, 42), ("福岡", 0, 0, 40),
        ("札幌", 0, 8, 46), ("横浜", 20, 20, 38), ("神戸", 0, 20, 36),
        ("那覇", 0, 0, 36),
    ]
    for (name, dx, dz, rad) in spots {
        let c = CITIES[cityIndex(name)]
        for _ in 0..<4 {
            let node = SCNNode(geometry: geos[Int(rng.next() * Float(geos.count)) % geos.count])
            node.addChildNode(blobShadow(radius: 0.55))
            peds.append(Pedestrian(node: node, cx: c.x + dx, cz: c.z + dz,
                                   radius: rad * rng.range(0.55, 1.0),
                                   angle: rng.range(0, 2 * Float.pi),
                                   speed: rng.range(0.05, 0.11) * (rng.next() < 0.5 ? 1 : -1)))
        }
    }
    return peds
}
