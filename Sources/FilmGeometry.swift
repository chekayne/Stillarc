// Adapted from Fotufilm, MUAStudio Inc. Apache-2.0. Extracted geometry, marks and DX code from PrintFrame.swift, lines 163–680.
import Foundation
public struct SheetFilmNotchCode: Codable, Equatable, Sendable {
    public struct Notch: Codable, Equatable, Sendable {
        public var position: Double
        public var width: Double
        public var depth: Double
        public init(position: Double, width: Double, depth: Double) {
            self.position = position; self.width = width; self.depth = depth
        }
    }
    public var source: String
    public var notches: [Notch]
    public init(source: String, notches: [Notch]) {
        self.source = source; self.notches = notches
    }
}

/// A representative cut from documented edge printing, viewed from the base side.
/// Coordinates are millimetres: x along transport, y across the film, origin lower left.
/// Boxes measured on developed film are marked in docs/print-frame-model.md; the others keep
/// their typeface's own proportions at the edge printer's height.
/// Unknown batch/roll numbers and machine-readable codes must not be fabricated.
public struct FilmEdgePrinting: Codable, Equatable, Sendable {
    public struct Mark: Codable, Equatable, Sendable {
        public var text: String
        public var xMM: Double
        public var yMM: Double
        public var widthMM: Double
        public var heightMM: Double
        /// The system typeface nearest the edge printer's; nil letters in the regular weight.
        public var face: Face?
        /// The letters are widened only by `spacedLetterWidth` and spaced out to fill the box,
        /// instead of being widened to it.
        public var spaced: Bool?
        /// On a roll printed by length (`frameMM`), how far along the film the mark comes again.
        public var repeatMM: Double?
        /// Whether the mark is a number that goes up by one each time it comes again.
        public var counts: Bool?
        /// A dot printer's exposures in a cut of film: x, y pairs in the film's millimetres.
        /// Filled in by `run`, never recorded with the stock.
        public var dots: [Double]?
    }
    /// System typefaces standing for the printers' own, by weight and construction. No
    /// manufacturer's font or logo is reproduced.
    public enum Face: String, Codable, Sendable {
        case light, medium, bold, geometric, futura, typewriter
        /// Fujifilm's 120 printer, which exposes each letter as a grid of dots (`EdgeDotFont`).
        case dots
    }
    /// How much wider than the typeface's own the letters of a `spaced` mark are.
    public static let spacedLetterWidth = 1.12
    /// The mark drawn as the printer's transport arrow under a half-frame number.
    public static let arrow = "→"
    /// Marks drawn as the solid wedge beside a 120 frame number, by the way it points, and as
    /// Agfa's barbed arrow.
    public static let wedgeRight = "►", wedgeLeft = "◄", barb = "➤"
    /// The radius of each of `Mark.dots` in a mark `heightMM` high.
    public static func dotRadiusMM(heightMM: Double) -> Double { EdgeDotFont.radius(heightMM: heightMM) }
    public var formatID: String
    public var sources: [String]
    public var marks: [Mark]
    /// The DX film edge barcode, on 135 negatives that carry one.
    public var dx: DXEdgeCode?
    /// Roll film is printed by length, whatever camera it goes in: each mark comes again every
    /// `repeatMM`, and the frame numbers every `frameMM`. Nil on film printed by the frame.
    public var frameMM: Double?
    /// Density of an exposed mark above minimum density in the red, green and blue records, where
    /// the maker's marks have a colour of their own. Nil takes the film type's.
    public var density: [Float]?

    /// One exposed bar of a machine-readable code, in the same millimetres as `marks`.
    public struct Bar: Codable, Equatable, Sendable {
        public var xMM: Double
        public var yMM: Double
        public var widthMM: Double
        public var heightMM: Double
    }

    /// The frame numbers a still cut can show: 0 before the first exposure, through the 38
    /// that a long-loaded 36-exposure roll reaches.
    public static let frameNumberRange: ClosedRange<Int> = 0...38
    /// The frame number the stock data is recorded at: its marks reading "1" and "1A" are the
    /// cut's frame number and half-frame number.
    public static let recordedFrameNumber = 1

    /// The DX codes along this cut of 135 film, on the rail below the lower perforations: the
    /// frame's, half a millimetre past its printed number, and the half frame's half a frame
    /// further on. The second runs off the cut, as a strip cut at a frame line does.
    public func barcode(frame: Int = recordedFrameNumber) -> [Bar] {
        guard formatID == "35mm", let dx else { return [] }
        let number = marks.first { $0.text == String(frame) && $0.yMM < DXEdgeCode.clockTrackMM.lowerBound }
        let start = number.map { $0.xMM + $0.widthMM + 0.5 } ?? 11.4
        return [(start, false), (start + 19, true)].flatMap {
            dx.bars(frame: frame, half: $1, startMM: $0)
        }
    }

    /// This cut renumbered as `frame`: its frame and half-frame numbers read `frame` and
    /// `frame`A, at their character pitch. On 135 a wider number grows back from its right edge,
    /// which keeps its place before the barcode, unless another mark stands there. Every other
    /// mark is the stock's own and stays.
    public func numbered(_ frame: Int) -> FilmEdgePrinting {
        let recorded = String(Self.recordedFrameNumber)
        var copy = self
        copy.marks = marks.map { mark in
            let text: String
            switch mark.text {
            case recorded: text = String(frame)
            case recorded + "A": text = "\(frame)A"
            default: return mark
            }
            var renumbered = mark
            renumbered.widthMM = mark.widthMM * Double(text.count) / Double(mark.text.count)
            let left = mark.xMM + mark.widthMM - renumbered.widthMM
            if formatID == "35mm", !marks.contains(where: {
                $0.text != Self.arrow && abs($0.yMM - mark.yMM) < 1 && $0.xMM < mark.xMM && $0.xMM + $0.widthMM > left - 0.3
            }) { renumbered.xMM = left }
            renumbered.text = text
            return renumbered
        }
        return copy
    }

    /// The cut `numbered(frame)` and the `frames - 1` cuts after it on the roll, each a frame's
    /// length, `pitchMM`, further along and numbered one on, as one length of film.
    public func run(from frame: Int, frames: Int, pitchMM: Double) -> FilmEdgePrinting {
        if let frameMM { return tape(from: frame, frameMM: frameMM, lengthMM: Double(max(frames, 1)) * pitchMM) }
        var copy = numbered(frame)
        copy.marks = (0..<max(frames, 1)).flatMap { index in
            numbered(frame + index).marks.map { mark in
                var moved = mark
                moved.xMM += Double(index) * pitchMM
                return moved
            }
        }
        return copy
    }

    /// `lengthMM` of a roll printed by length, cut so that frame number `frame` stands where the
    /// stock records its first. The marks between the numbers fall wherever the roll puts them.
    private func tape(from frame: Int, frameMM: Double, lengthMM: Double) -> FilmEdgePrinting {
        let start = Double(frame - Self.recordedFrameNumber) * frameMM
        // A number before a left-pointing wedge ends at it; any other starts at its own place.
        let endsAtWedge = marks.contains { $0.text == Self.wedgeLeft }
        var copy = self
        copy.marks = marks.flatMap { mark -> [Mark] in
            let pitch = mark.repeatMM ?? frameMM, base = Int(mark.text) ?? 0
            let first = Int(((start - mark.xMM - mark.widthMM * 2) / pitch).rounded(.up))
            let last = Int(((start + lengthMM - mark.xMM) / pitch).rounded(.down))
            guard first <= last else { return [] }
            return (first...last).compactMap { index in
                var moved = mark
                moved.repeatMM = nil
                moved.counts = nil
                moved.xMM = mark.xMM + Double(index) * pitch - start
                if mark.counts == true {
                    // No roll is numbered below its first frame, unless that is the one asked for.
                    guard index >= min(0, frame - Self.recordedFrameNumber) else { return nil }
                    moved.text = String(base + index)
                    moved.widthMM = mark.widthMM * Double(moved.text.count) / Double(mark.text.count)
                    if endsAtWedge { moved.xMM += mark.widthMM - moved.widthMM }
                }
                guard moved.xMM < lengthMM, moved.xMM + moved.widthMM > 0 else { return nil }
                if mark.face == .dots { moved.dots = EdgeDotFont.dots(moved, bold: mark.counts == true) }
                return moved
            }
        }
        return copy
    }

    /// The DX codes along `run(from:frames:pitchMM:)`: each frame's own, where its cut puts them.
    public func barcodeRun(from frame: Int, frames: Int, pitchMM: Double) -> [Bar] {
        (0..<max(frames, 1)).flatMap { index in
            numbered(frame + index).barcode(frame: frame + index).map { bar in
                var moved = bar
                moved.xMM += Double(index) * pitchMM
                return moved
            }
        }
    }
}

/// The letters of a dot edge printer, seven rows high, as Fujifilm's 120 rolls carry them.
enum EdgeDotFont {
    /// A dot's diameter in dot rows: neighbours touch, so a stroke reads as a line of beads.
    static let diameter = 1.1

    /// Rows from the top, a bit for each column from the left.
    private static let glyphs: [Character: [String]] = [
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
        "3": ["01110", "10001", "00001", "00110", "00001", "10001", "01110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        "A": ["00100", "01010", "10001", "10001", "11111", "10001", "10001"],
        "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
        "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
        "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
        "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
        "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
        "I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
        "J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
        "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
        "N": ["10001", "11001", "11001", "10101", "10011", "10011", "10001"],
        "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
        "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
        "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
        "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
        "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
        "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
        "Ⅲ": ["1111111", "0101010", "0101010", "0101010", "0101010", "0101010", "1111111"],
        "◄": ["0000000000011111", "0000000011111111", "0000111111111111", "1111111111111111",
              "0000111111111111", "0000000011111111", "0000000000011111"],
    ]

    /// Whether every character of `text` has a shape.
    static func covers(_ text: String) -> Bool { !text.isEmpty && text.allSatisfy { glyphs[$0] != nil } }

    /// Columns between the starts of neighbouring letters, and of the double-struck numbers.
    private static let pitch = 7, boldPitch = 8

    /// The dots of `mark` as x, y pairs filling its box, y up. A frame number is struck twice
    /// side by side, and a 6 or 9 takes the full stop that says which way up it is.
    static func dots(_ mark: FilmEdgePrinting.Mark, bold: Bool) -> [Double] {
        var filled = Set<SIMD2<Int>>(), column = 0
        for character in mark.text {
            guard let rows = glyphs[character] else { column += pitch; continue }
            for (y, row) in rows.enumerated() {
                for (x, bit) in row.enumerated() where bit == "1" {
                    for strike in 0...(bold ? 1 : 0) { filled.insert(SIMD2(column + x + strike, 6 - y)) }
                }
            }
            column += max(bold ? boldPitch : pitch, rows[0].count + 1)
        }
        guard let left = filled.map(\.x).min(), let right = filled.map(\.x).max() else { return [] }
        // Digits keep the width of a full one, standing at the box's right edge.
        let span = bold ? Double((mark.text.count - 1) * boldPitch + 5) : Double(max(right - left, 1))
        let radius = radius(heightMM: mark.heightMM)
        let across = (mark.widthMM - 2 * radius) / span, up = (mark.heightMM - 2 * radius) / 6
        let origin = mark.xMM + mark.widthMM - radius - Double(right) * across
        if bold, mark.text == "6" || mark.text == "9" {
            for dot in [SIMD2(right + 2, 0), SIMD2(right + 3, 0)] { filled.insert(dot) }
        }
        return filled.sorted { ($0.x, $0.y) < ($1.x, $1.y) }.flatMap {
            [origin + Double($0.x) * across, mark.yMM + radius + Double($0.y) * up]
        }
    }

    /// The radius of a dot in a mark `heightMM` high.
    static func radius(heightMM: Double) -> Double { diameter * heightMM / (6 + diameter) / 2 }
}

/// The DX film edge barcode (ISO 1007, ANSI PH1.14), printed as a latent image along 135
/// negative film: a clock track and a data track of 31 cells, the data being the stock's DX
/// number and the frame number, repeated every half frame. Only the DX number is stock data;
/// no batch or roll serial is encoded. Cell layout follows Kodak's US 4,965,628; positions
/// follow the ANSI PH1.14 figures quoted in US 5,448,049. See docs/print-frame-model.md.
public struct DXEdgeCode: Codable, Equatable, Sendable {
    /// The product class, 1 to 127.
    public var part1: Int
    /// The specifier within the class, 0 to 15.
    public var part2: Int
    /// Where the number is documented.
    public var source: String

    public init(part1: Int, part2: Int, source: String) {
        self.part1 = part1; self.part2 = part2; self.source = source
    }

    /// Width of one cell along the film, measured on developed Kodak and Fujifilm rolls against
    /// their perforation pitch. The standard's minimum bar is 0.381 mm.
    public static let cellMM = 0.409
    /// The data track, from the film's edge, and the clock track against it, up between the
    /// perforations, as distances from the edge. On film the two tracks touch.
    public static let dataTrackMM = 0.0...1.0
    public static let clockTrackMM = 1.0...2.15

    /// The 31 cells of the code for `frame` (0 to 63) and its half frame: entry, part 1, a
    /// blank, part 2, frame number, half-frame flag, a blank, even parity over the 18 data bits,
    /// exit. True is an exposed mark.
    public func cells(frame: Int, half: Bool) -> (data: [Bool], clock: [Bool]) {
        func bits(_ value: Int, _ count: Int) -> [Bool] {
            (0..<count).map { value >> (count - 1 - $0) & 1 == 1 }
        }
        let first: [Bool] = bits(part1, 7), second: [Bool] = bits(part2, 4)
        let count: [Bool] = bits(frame & 63, 6)
        let payload: [Bool] = first + second + count + [half]
        let parity = payload.filter { $0 }.count % 2 == 1
        // Joined a piece at a time: one long sum of array literals and calls is past what Swift
        // 6.2's type checker solves on Linux.
        var data: [Bool] = [true, false, true, false, true, false]
        data += first
        data.append(false)
        data += second
        data += count
        data += [half, false, parity, false, true, false, true]
        // The clock track is the same in every code.
        let clock = "1111101010101010101010101010111".map { $0 == "1" }
        return (data, clock)
    }

    /// The code's exposed bars from `startMM` along the film, adjacent marks run together.
    func bars(frame: Int, half: Bool, startMM: Double) -> [FilmEdgePrinting.Bar] {
        let (data, clock) = cells(frame: frame, half: half)
        func runs(_ cells: [Bool], _ track: ClosedRange<Double>) -> [FilmEdgePrinting.Bar] {
            var result: [FilmEdgePrinting.Bar] = []
            var index = 0
            while index < cells.count {
                guard cells[index] else { index += 1; continue }
                let first = index
                while index < cells.count, cells[index] { index += 1 }
                result.append(.init(xMM: startMM + Double(first) * Self.cellMM, yMM: track.lowerBound,
                                    widthMM: Double(index - first) * Self.cellMM,
                                    heightMM: track.upperBound - track.lowerBound))
            }
            return result
        }
        return runs(data, Self.dataTrackMM) + runs(clock, Self.clockTrackMM)
    }
}

/// The camera a 135 Film Border's picture was exposed in (Camera).
public enum FilmBorderCamera: String, CaseIterable, Codable, Sendable, Identifiable {
    /// A 35mm or panoramic camera, whose gate stands between the perforation rows.
    case panoramic
    /// A medium-format camera loaded with 135: its taller gate exposes the film to both edges,
    /// across the perforations and the edge printing.
    case mediumFormatBack
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .panoramic: return "35mm or Panoramic Camera"
        case .mediumFormatBack: return "Medium-Format Back"
        }
    }
    public var detail: String {
        switch self {
        case .panoramic: return "The picture stands between the perforations, as a 35mm or panoramic camera's gate exposes it."
        case .mediumFormatBack: return "135 in a medium-format camera: the picture runs across the perforations to the film's edges."
        }
    }
}

/// Millimetre geometry before the finished photograph is fitted into the camera aperture.
/// x runs across the film, y along transport, except 135 stills which transport horizontally.
public struct FilmBorderGeometry: Codable, Equatable, Sendable {
    public struct PerforationDimensions: Codable, Equatable, Sendable {
        public let width: Double
        public let height: Double
        public let radius: Double
        public let edge: Double
    }
    public enum Perforation: String, Codable, Sendable {
        case kodakStandard, bellHowell, sixteen, superEight, sixtyFive
        public var dimensions: PerforationDimensions {
            switch self {
            case .kodakStandard: return .init(width: 2.794, height: 1.981, radius: 0.51, edge: 2.01)
            case .bellHowell: return .init(width: 2.794, height: 1.854, radius: 0, edge: 2.01)
            case .sixteen: return .init(width: 1.829, height: 1.270, radius: 0.25, edge: 0.914)
            case .superEight: return .init(width: 0.914, height: 1.143, radius: 0.13, edge: 0.51)
            // The KS hole of 35 mm, further in from the edge.
            case .sixtyFive: return .init(width: 2.794, height: 1.981, radius: 0.51, edge: 2.97)
            }
        }
    }
    public let widthMM: Double
    public let heightMM: Double
    public let apertureX: Double
    public private(set) var apertureY: Double
    public let apertureWidth: Double
    public private(set) var apertureHeight: Double
    public let perforation: Perforation?
    public let pitchMM: Double
    public let rows: Int
    public let horizontalTransport: Bool
    public let isInstant: Bool
    public let isSheet: Bool
    /// The frames' length of roll this cut runs across, one long picture exposed over them
    /// (`spanning`). The size and aperture above are the whole cut's.
    public private(set) var frames = 1
    /// Whether the aperture runs across the film to both edges (`exposingEdges`).
    public private(set) var exposesEdges = false

    /// How many frames a panorama can run across.
    public static let frameCountRange: ClosedRange<Int> = 1...4

    /// Whether one picture can run across several frames' length of this cut: 135 and 120 still
    /// roll film in a panoramic camera. A motion-picture frame is a fixed gate, and sheets and
    /// instant prints are single.
    public var spansFrames: Bool {
        !isSheet && !isInstant && (horizontalTransport || perforation == nil)
    }

    /// Whether a taller gate can expose this cut to its edges: 135, whose width is less than a
    /// medium-format camera's gate.
    public var opensToEdges: Bool { horizontalTransport && !isSheet && !isInstant }

    /// This cut exposed across its whole width, as 135 is in a medium-format camera: the aperture
    /// reaches both cut edges, over the perforations and edge printing, along the same length.
    public func exposingEdges() -> Self {
        guard opensToEdges, !exposesEdges else { return self }
        var cut = self
        cut.apertureY = 0
        cut.apertureHeight = heightMM
        cut.exposesEdges = true
        return cut
    }

    /// Whether the perforations are cut into the picture's side, as on 8 mm film, though the gate
    /// stops short of the film's edge.
    public var perforationsCutPicture: Bool {
        guard !exposesEdges, !horizontalTransport, let hole = perforation?.dimensions else { return false }
        return hole.edge + hole.width > apertureX
    }

    /// One frame's length of film along transport: the camera's frame advance.
    public var frameLengthMM: Double { (horizontalTransport ? widthMM : heightMM) / Double(frames) }

    /// This cut run on to `count` frames' length, exposed as one picture: a panoramic camera's
    /// wider gate, or 135 in a medium-format camera, advanced that far between exposures. The
    /// film and its aperture run on by a frame's length for each frame, the aperture unbroken.
    /// A gauge that does not `spansFrames` keeps one frame.
    public func spanning(_ count: Int) -> Self {
        let count = spansFrames
            ? min(max(count, Self.frameCountRange.lowerBound), Self.frameCountRange.upperBound) : 1
        guard count != frames else { return self }
        let length = frameLengthMM
        let aperture = (horizontalTransport ? apertureWidth : apertureHeight) - Double(frames - 1) * length
        let span = Double(count) * length, opening = aperture + Double(count - 1) * length
        var cut = Self(widthMM: horizontalTransport ? span : widthMM,
                       heightMM: horizontalTransport ? heightMM : span,
                       apertureX: apertureX, apertureY: apertureY,
                       apertureWidth: horizontalTransport ? opening : apertureWidth,
                       apertureHeight: horizontalTransport ? apertureHeight : opening,
                       perforation: perforation, pitchMM: pitchMM, rows: rows,
                       horizontalTransport: horizontalTransport, isInstant: isInstant, isSheet: isSheet)
        cut.frames = count
        return exposesEdges ? cut.exposingEdges() : cut
    }

    /// The gauge whose edge printing this one carries: the same film behind another camera gate.
    func edgePrintingID(_ formatID: String?) -> String? {
        switch formatID {
        case "standard16": return "16mm"
        case "academy35": return "super35"
        default: return formatID
        }
    }

    /// Camera apertures and pitch are physical format data; a nonmatching crop is fitted inside
    /// that aperture without stretching it. See docs/print-frame-model.md for sources/conventions.
    public static func preset(_ id: String, motionPictureStock: Bool = false) -> Self? {
        switch id {
        case "35mm":
            let pitch = motionPictureStock ? 4.74 : 4.75
            return Self(widthMM: pitch * 8, heightMM: 35,
                        apertureX: (pitch * 8 - 36) / 2, apertureY: 5.5,
                        apertureWidth: 36, apertureHeight: 24,
                        perforation: motionPictureStock ? .bellHowell : .kodakStandard,
                        pitchMM: pitch, rows: 2, horizontalTransport: true, isInstant: false, isSheet: false)
        case "super35":
            return Self(widthMM: 35, heightMM: 18.96, apertureX: 5.04, apertureY: 0.145,
                        apertureWidth: 24.92, apertureHeight: 18.67, perforation: .bellHowell,
                        pitchMM: 4.74, rows: 2, horizontalTransport: false, isInstant: false, isSheet: false)
        case "16mm": // The app's 16 mm choice is a single-perforation Super 16 camera gate.
            return Self(widthMM: 16, heightMM: 7.605, apertureX: 2.85, apertureY: 0.0925,
                        apertureWidth: 12.35, apertureHeight: 7.42, perforation: .sixteen,
                        pitchMM: 7.605, rows: 1, horizontalTransport: false, isInstant: false, isSheet: false)
        case "standard16": // Double-perforated, with the gate centred between its rows.
            return Self(widthMM: 16, heightMM: 7.605, apertureX: 2.87, apertureY: 0.0575,
                        apertureWidth: 10.26, apertureHeight: 7.49, perforation: .sixteen,
                        pitchMM: 7.605, rows: 2, horizontalTransport: false, isInstant: false, isSheet: false)
        case "academy35": // The strip kept for a print's soundtrack stays unexposed on the left.
            return Self(widthMM: 35, heightMM: 18.96, apertureX: 7.775, apertureY: 1.48,
                        apertureWidth: 21.95, apertureHeight: 16, perforation: .bellHowell,
                        pitchMM: 4.74, rows: 2, horizontalTransport: false, isInstant: false, isSheet: false)
        case "65mm":
            return Self(widthMM: 64.97, heightMM: 23.70, apertureX: 6.245, apertureY: 0.345,
                        apertureWidth: 52.48, apertureHeight: 23.01, perforation: .sixtyFive,
                        pitchMM: 4.74, rows: 2, horizontalTransport: false, isInstant: false, isSheet: false)
        // An 8 mm camera's gate opens onto the perforation, and the picture runs a little under it.
        case "8mm": // 16 mm film run twice and slit: its holes, at half the pitch.
            return Self(widthMM: 7.975, heightMM: 3.81, apertureX: 2.66, apertureY: 0.065,
                        apertureWidth: 4.88, apertureHeight: 3.68, perforation: .sixteen,
                        pitchMM: 3.81, rows: 1, horizontalTransport: false, isInstant: false, isSheet: false)
        case "super8":
            return Self(widthMM: 7.976, heightMM: 4.234, apertureX: 1.38, apertureY: 0.112,
                        apertureWidth: 5.79, apertureHeight: 4.01, perforation: .superEight,
                        pitchMM: 4.234, rows: 1, horizontalTransport: false, isInstant: false, isSheet: false)
        case "120":
            return Self(widthMM: 61, heightMM: 60, apertureX: 2.5, apertureY: 2,
                        apertureWidth: 56, apertureHeight: 56, perforation: nil,
                        pitchMM: 0, rows: 0, horizontalTransport: false, isInstant: false, isSheet: false)
        case "4x5":
            return Self(widthMM: 100, heightMM: 125, apertureX: 2.5, apertureY: 2.5,
                        apertureWidth: 95, apertureHeight: 120, perforation: nil,
                        pitchMM: 0, rows: 0, horizontalTransport: false, isInstant: false, isSheet: true)
        case "instaxmini":
            return Self(widthMM: 54, heightMM: 86, apertureX: 4, apertureY: 20,
                        apertureWidth: 46, apertureHeight: 62, perforation: nil,
                        pitchMM: 0, rows: 0, horizontalTransport: false, isInstant: true, isSheet: false)
        case "instaxsquare":
            return Self(widthMM: 72, heightMM: 86, apertureX: 5, apertureY: 19,
                        apertureWidth: 62, apertureHeight: 62, perforation: nil,
                        pitchMM: 0, rows: 0, horizontalTransport: false, isInstant: true, isSheet: false)
        case "instaxwide":
            return Self(widthMM: 108, heightMM: 86, apertureX: 4.5, apertureY: 19.5,
                        apertureWidth: 99, apertureHeight: 62, perforation: nil,
                        pitchMM: 0, rows: 0, horizontalTransport: false, isInstant: true, isSheet: false)
        default: return nil
        }
    }
}

