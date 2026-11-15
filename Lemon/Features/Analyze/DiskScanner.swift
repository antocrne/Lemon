import SwiftUI

enum FileKind: String, CaseIterable {
    case folder, app, image, video, audio, archive, diskImage, document, developer, design, data, other

    var label: String {
        switch self {
        case .folder: "Dossiers"
        case .app: "Apps"
        case .image: "Images"
        case .video: "Vidéos"
        case .audio: "Audio"
        case .archive: "Archives"
        case .diskImage: "Images disque"
        case .document: "Documents"
        case .developer: "Fichiers de dev"
        case .design: "Design"
        case .data: "Données"
        case .other: "Autres"
        }
    }

    var color: Color {
        switch self {
        case .folder: Citrus.lemon
        case .app: Citrus.orange
        case .image: Citrus.grapefruit
        case .video: Citrus.fingerLime
        case .audio: Citrus.bergamot
        case .archive: Citrus.lime
        case .diskImage: Citrus.kumquat
        case .document: Citrus.sky
        case .developer: Citrus.leaf
        case .design: Citrus.bloodOrange
        case .data: Citrus.yuzu
        case .other: Citrus.sand
        }
    }

    var symbol: String {
        switch self {
        case .folder: "folder.fill"
        case .app: "app.fill"
        case .image: "photo"
        case .video: "film"
        case .audio: "waveform"
        case .archive: "archivebox"
        case .diskImage: "opticaldiscdrive"
        case .document: "doc.text"
        case .developer: "chevron.left.forwardslash.chevron.right"
        case .design: "paintbrush.pointed"
        case .data: "cylinder"
        case .other: "doc"
        }
    }

    static func of(name: String, isDirectory: Bool) -> FileKind {
        let ext = (name as NSString).pathExtension.lowercased()
        if ext == "app" { return .app }
        if isDirectory && !["photoslibrary", "fcpbundle", "logicx", "xcarchive"].contains(ext) { return .folder }
        switch ext {
        case "jpg", "jpeg", "png", "heic", "gif", "tiff", "tif", "raw", "cr2", "nef", "arw", "dng", "webp", "bmp", "photoslibrary": return .image
        case "mov", "mp4", "m4v", "avi", "mkv", "webm", "fcpbundle", "braw": return .video
        case "mp3", "m4a", "wav", "aiff", "aif", "flac", "aac", "logicx", "band": return .audio
        case "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "zst": return .archive
        case "dmg", "iso", "pkg", "mpkg", "xip", "sparseimage", "sparsebundle", "img": return .diskImage
        case "pdf", "doc", "docx", "pages", "key", "keynote", "numbers", "xls", "xlsx", "ppt", "pptx", "txt", "rtf", "md", "epub": return .document
        case "swift", "js", "ts", "py", "rb", "go", "rs", "c", "h", "m", "cpp", "java", "kt", "json", "yml", "yaml", "xcarchive", "ipa", "jar", "o", "a", "dylib": return .developer
        case "psd", "ai", "sketch", "fig", "xd", "afdesign", "afphoto", "blend", "c4d", "indd": return .design
        case "db", "sqlite", "sqlite3", "csv", "parquet", "vmdk", "vdi", "qcow2", "bin", "dat", "log": return .data
        default: return .other
        }
    }
}

struct DiskEntry: Identifiable, Hashable {
    let id: String
    let name: String
    let isDirectory: Bool
    let kind: FileKind
    var size: Int64
    var sized: Bool

    var path: String { id }
}

enum DiskScanner {
    /// Liste immédiate d'un dossier : les fichiers ont déjà leur taille, les dossiers seront mesurés ensuite.
    static func list(_ dir: String, includeHidden: Bool) -> [DiskEntry] {
        DiskUsage.children(of: dir, includeHidden: includeHidden).compactMap { path in
            var st = stat()
            guard lstat(path, &st) == 0 else { return nil }
            let isLink = (st.st_mode & S_IFMT) == S_IFLNK
            let isDir = (st.st_mode & S_IFMT) == S_IFDIR
            let name = (path as NSString).lastPathComponent
            let display = name.hasSuffix(".app") ? name : FileManager.default.displayName(atPath: path)
            return DiskEntry(id: path, name: display, isDirectory: isDir && !isLink,
                             kind: FileKind.of(name: name, isDirectory: isDir && !isLink),
                             size: isDir && !isLink ? 0 : Int64(st.st_blocks) * 512,
                             sized: !(isDir && !isLink))
        }
    }
}

/// Disposition « squarified » : des rectangles aussi carrés que possible.
enum Treemap {
    static func layout(_ values: [Double], in rect: CGRect) -> [CGRect] {
        var result = [CGRect](repeating: .zero, count: values.count)
        let total = values.reduce(0, +)
        guard total > 0, rect.width > 0, rect.height > 0 else { return result }
        let scale = Double(rect.width * rect.height) / total
        let areas = values.map { $0 * scale }
        var remaining = rect
        var i = 0
        while i < areas.count {
            let side = Double(min(remaining.width, remaining.height))
            var row = [areas[i]]
            var j = i + 1
            while j < areas.count {
                let candidate = row + [areas[j]]
                if worst(candidate, side) <= worst(row, side) { row = candidate; j += 1 } else { break }
            }
            let sum = row.reduce(0, +)
            if remaining.width >= remaining.height {
                let w = CGFloat(sum / Double(remaining.height))
                var y = remaining.minY
                for (k, a) in row.enumerated() {
                    let h = CGFloat(a) / max(w, 0.0001)
                    result[i + k] = CGRect(x: remaining.minX, y: y, width: w, height: h)
                    y += h
                }
                remaining = CGRect(x: remaining.minX + w, y: remaining.minY, width: max(0, remaining.width - w), height: remaining.height)
            } else {
                let h = CGFloat(sum / Double(remaining.width))
                var x = remaining.minX
                for (k, a) in row.enumerated() {
                    let w = CGFloat(a) / max(h, 0.0001)
                    result[i + k] = CGRect(x: x, y: remaining.minY, width: w, height: h)
                    x += w
                }
                remaining = CGRect(x: remaining.minX, y: remaining.minY + h, width: remaining.width, height: max(0, remaining.height - h))
            }
            i = j
        }
        return result
    }

    private static func worst(_ row: [Double], _ side: Double) -> Double {
        let sum = row.reduce(0, +)
        guard let mx = row.max(), let mn = row.min(), sum > 0, mn > 0 else { return .infinity }
        let s2 = side * side, sum2 = sum * sum
        return max(s2 * mx / sum2, sum2 / (s2 * mn))
    }
}
