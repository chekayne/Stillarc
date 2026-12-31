// Adapted from DhaliwalX/fotufilm-engine, Sources/FotufilmCore/LightLeak.swift
// Apache-2.0. Isolated the slit integration as Slit without film profile dependencies.
import Foundation
enum Slit {
    // MARK: - Geometry

    /// Gauss–Legendre nodes and weights on [-1, 1], 16 points: exact for the bare slit, whose
    /// integrand is cos φ, to single precision, and smooth enough in angle for the attenuated one.
    private static let legendre: [(x: Float, w: Float)] = {
        let n = 16
        return (1...n).map { i -> (x: Float, w: Float) in
            var x = cos(Double.pi * (Double(i) - 0.25) / (Double(n) + 0.5))
            var derivative = 0.0
            for _ in 0..<32 {
                var p0 = 1.0, p1 = x
                for k in 2...n {
                    let p2 = ((2 * Double(k) - 1) * x * p1 - (Double(k) - 1) * p0) / Double(k)
                    p0 = p1; p1 = p2
                }
                derivative = Double(n) * (x * p1 - p0) / (x * x - 1)
                x -= p1 / derivative
            }
            return (Float(x), Float(2 / ((1 - x * x) * derivative * derivative)))
        }
    }()

    /// Irradiance of an isotropic slit at `distance` off the film, `depth` in from the edge it
    /// stands by and `lateral` along it from its centre, with each ray weighted by `reach` of its
    /// incidence cosine; relative to the bare irradiance at the edge in front of the slit's
    /// centre. Substituting u = ρ tan φ along the slit, with ρ² = depth² + distance²,
    /// `E = distance/ρ² ∫ cos φ · reach(distance/ρ · cos φ) dφ`.
    static func slit(depth: Float, lateral: Float, halfOpening: Float, distance: Float,
                     reach: (Float) -> Float) -> Float {
        let h = max(distance, 1e-4), a = max(halfOpening, 1e-4)
        let rho = (depth * depth + h * h).squareRoot()
        let lower = atan((-a - lateral) / rho), upper = atan((a - lateral) / rho)
        let middle = (upper + lower) / 2, half = (upper - lower) / 2
        var sum: Float = 0
        for node in legendre {
            let phi = middle + half * node.x
            sum += node.w * cos(phi) * reach(h / rho * cos(phi))
        }
        let edge = 2 * a / (h * (h * h + a * a).squareRoot())
        return h / (rho * rho) * half * sum / edge
    }

    /// The bare slit, `slit` with every ray admitted.
    public static func irradiance(depth: Float, lateral: Float, halfOpening: Float,
                                  distance: Float) -> Float {
        slit(depth: depth, lateral: lateral, halfOpening: halfOpening, distance: distance) { _ in 1 }
    }
}
