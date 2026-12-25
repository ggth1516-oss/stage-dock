import CoreGraphics
import Foundation

/// Pure workspace auto-grid and saved-frame layout calculator.
public enum WorkspaceEngine: Sendable {
    public static func computeFrames(
        for bundleIds: [String],
        in visibleFrame: CGRect,
        mode: WorkspaceLayoutMode,
        savedFrames: [String: CGRect] = [:],
        gap: CGFloat = 8
    ) -> [String: CGRect] {
        guard !bundleIds.isEmpty, visibleFrame.width > 0, visibleFrame.height > 0 else {
            return [:]
        }

        let area = visibleFrame.insetBy(dx: gap, dy: gap)

        switch mode {
        case .savedFrames:
            var result: [String: CGRect] = [:]
            var missing: [String] = []
            for bundleId in bundleIds {
                if let saved = savedFrames[bundleId] {
                    if saved.width > 0, saved.width <= 1.0, saved.height > 0, saved.height <= 1.0 {
                        let denormalized = CGRect(
                            x: visibleFrame.minX + saved.origin.x * visibleFrame.width,
                            y: visibleFrame.minY + saved.origin.y * visibleFrame.height,
                            width: max(120, saved.width * visibleFrame.width),
                            height: max(80, saved.height * visibleFrame.height)
                        )
                        result[bundleId] = denormalized
                    } else if saved.width >= 120, saved.height >= 80 {
                        result[bundleId] = saved
                    } else {
                        missing.append(bundleId)
                    }
                } else {
                    missing.append(bundleId)
                }
            }
            if !missing.isEmpty {
                let fallback = compute5050(for: missing, in: area, gap: gap)
                for (k, v) in fallback {
                    result[k] = v
                }
            }
            return result

        case .autoGrid5050:
            return compute5050(for: bundleIds, in: area, gap: gap)

        case .autoGrid6040:
            return compute6040(for: bundleIds, in: area, gap: gap)

        case .autoGrid3Cols:
            return compute3Cols(for: bundleIds, in: area, gap: gap)
        }
    }

    private static func compute5050(for bundleIds: [String], in area: CGRect, gap: CGFloat) -> [String: CGRect] {
        if bundleIds.count == 1 {
            return [bundleIds[0]: area]
        }

        let leftCount = (bundleIds.count + 1) / 2
        let rightCount = bundleIds.count - leftCount
        let colWidth = floor((area.width - gap) / 2.0)

        var result: [String: CGRect] = [:]
        for idx in 0..<leftCount {
            let rowHeight = floor((area.height - gap * CGFloat(max(leftCount - 1, 0))) / CGFloat(leftCount))
            // AppKit coordinates: top row starts from maxY downward
            let y = area.maxY - rowHeight - CGFloat(idx) * (rowHeight + gap)
            result[bundleIds[idx]] = CGRect(x: area.minX, y: y, width: colWidth, height: rowHeight)
        }
        for idx in 0..<rightCount {
            let rowHeight = floor((area.height - gap * CGFloat(max(rightCount - 1, 0))) / CGFloat(rightCount))
            let y = area.maxY - rowHeight - CGFloat(idx) * (rowHeight + gap)
            result[bundleIds[leftCount + idx]] = CGRect(x: area.minX + colWidth + gap, y: y, width: area.width - colWidth - gap, height: rowHeight)
        }
        return result
    }

    private static func compute6040(for bundleIds: [String], in area: CGRect, gap: CGFloat) -> [String: CGRect] {
        if bundleIds.count == 1 {
            return [bundleIds[0]: area]
        }

        let leftWidth = floor((area.width - gap) * 0.6)
        let rightWidth = area.width - gap - leftWidth
        var result: [String: CGRect] = [
            bundleIds[0]: CGRect(x: area.minX, y: area.minY, width: leftWidth, height: area.height)
        ]

        let rightIDs = Array(bundleIds.dropFirst())
        let rowHeight = floor((area.height - gap * CGFloat(max(rightIDs.count - 1, 0))) / CGFloat(rightIDs.count))
        for (idx, bundleId) in rightIDs.enumerated() {
            let y = area.maxY - rowHeight - CGFloat(idx) * (rowHeight + gap)
            result[bundleId] = CGRect(x: area.minX + leftWidth + gap, y: y, width: rightWidth, height: rowHeight)
        }
        return result
    }

    private static func compute3Cols(for bundleIds: [String], in area: CGRect, gap: CGFloat) -> [String: CGRect] {
        if bundleIds.count <= 2 {
            return compute5050(for: bundleIds, in: area, gap: gap)
        }
        let colCount = 3
        let colWidth = floor((area.width - gap * CGFloat(colCount - 1)) / CGFloat(colCount))
        var columns: [[String]] = Array(repeating: [], count: colCount)
        for (idx, bundleId) in bundleIds.enumerated() {
            columns[idx % colCount].append(bundleId)
        }

        var result: [String: CGRect] = [:]
        for (colIdx, colItems) in columns.enumerated() where !colItems.isEmpty {
            let x = area.minX + CGFloat(colIdx) * (colWidth + gap)
            let w = (colIdx == colCount - 1) ? (area.maxX - x) : colWidth
            let rowHeight = floor((area.height - gap * CGFloat(max(colItems.count - 1, 0))) / CGFloat(colItems.count))
            for (rowIdx, bundleId) in colItems.enumerated() {
                let y = area.maxY - rowHeight - CGFloat(rowIdx) * (rowHeight + gap)
                result[bundleId] = CGRect(x: x, y: y, width: w, height: rowHeight)
            }
        }
        return result
    }
}
