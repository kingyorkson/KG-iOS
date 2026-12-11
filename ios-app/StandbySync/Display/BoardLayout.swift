import SwiftUI

/// Slot geometry shared by the phone preview and the external display. The
/// proportions match the Roku renderer (same padding, same relative gap) so the
/// layout does not jump when it moves from the phone to the TV.
struct BoardLayout {
    let size: CGSize
    let cols: Int
    let rows: Int
    let gap: CGFloat

    var pad: CGFloat { max(4, size.width * 0.025) }
    var gapPx: CGFloat { size.width * (gap / 1920.0) }

    var cellSize: CGSize {
        let usableW = max(1, size.width - pad * 2)
        let usableH = max(1, size.height - pad * 2)
        let c = CGFloat(max(1, cols))
        let r = CGFloat(max(1, rows))
        return CGSize(
            width: max(1, (usableW - gapPx * (c - 1)) / c),
            height: max(1, (usableH - gapPx * (r - 1)) / r)
        )
    }

    func frame(r row: Int, c column: Int, spanW: Int = 1, spanH: Int = 1) -> CGRect {
        let cell = cellSize
        let x = pad + CGFloat(column) * (cell.width + gapPx)
        let y = pad + CGFloat(row) * (cell.height + gapPx)
        let w = cell.width * CGFloat(spanW) + gapPx * CGFloat(max(0, spanW - 1))
        let h = cell.height * CGFloat(spanH) + gapPx * CGFloat(max(0, spanH - 1))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Width / height for a board with this shape. Cells are slightly taller
    /// than wide, like a 1080p TV with a 48pt safe area.
    static func aspect(cols: Int, rows: Int) -> CGFloat {
        let shape = CGFloat(max(1, cols)) * 0.927 / CGFloat(max(1, rows))
        return max(0.5, shape)
    }
}
