import CryptoKit
import Foundation
import Photos
import UIKit
import Vision

/// 操作按钮 / 快捷指令的「识屏」链路：一张图 → Vision OCR → 交给解析核心。
///
/// 为什么不在 App 里直接截屏：iOS 不允许一个 App 去截别的 App 的屏幕。
/// 所以截图由快捷指令里的系统「截屏」动作完成，再把那张图直接交给 App 的 Intent 认字。
/// 相册只作为兜底（快捷指令没接线时，退回去找最近一张截图）。
enum ScreenshotScanner {
    struct Capture {
        var text: String
        var identifier: String
    }

    enum Failure: LocalizedError {
        case denied
        case noScreenshot
        case noInput
        case emptyText

        var errorDescription: String? {
            switch self {
            case .denied:
                return "没有相册权限。设置 → 取件噜 → 照片 → 允许访问全部照片。"
            case .noScreenshot:
                return "最近没找到截图，也没收到快捷指令传进来的图。"
            case .noInput:
                return "快捷指令没把截屏传进来：长按「识屏取件码」，把上一步「截屏」的结果拖到「截图」框里。"
            case .emptyText:
                return "截图里没读到文字，把取件码放大一点再试。"
            }
        }
    }

    /// 识别快捷指令直接传进来的那张图。不走相册，因此不弹任何权限。
    static func recognize(imageData data: Data) async throws -> Capture {
        guard let image = UIImage(data: data) else { throw Failure.noInput }
        let text = try await recognize(in: image)
        let merged = mergeWrappedLines(text)
        guard !merged.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Failure.emptyText
        }
        let digest = SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
        return Capture(text: merged, identifier: "img-\(digest)")
    }

    /// 取最近一张截图并识别文字。`maxAge` 兜住「按了按钮但识别到的是十分钟前那张」的情况。
    static func latestScreenshot(maxAge: TimeInterval = 180) async throws -> Capture {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { throw Failure.denied }

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 15
        options.predicate = NSPredicate(format: "creationDate >= %@", Date().addingTimeInterval(-maxAge) as NSDate)

        let assets = PHAsset.fetchAssets(with: .image, options: options)

        // 优先真正的「截屏」子类型；从相册拖进来的图没有这个标记，退到最近一张照片
        var screenshot: PHAsset?
        var newest: PHAsset?
        assets.enumerateObjects { asset, _, stop in
            if newest == nil { newest = asset }
            if asset.mediaSubtypes.contains(.photoScreenshot) {
                screenshot = asset
                stop.pointee = true
            }
        }
        guard let target = screenshot ?? newest else { throw Failure.noScreenshot }

        let image = try await image(for: target)
        let text = try await recognize(in: image)
        let merged = mergeWrappedLines(text)
        guard !merged.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Failure.emptyText
        }
        return Capture(text: merged, identifier: target.localIdentifier)
    }

    /// OCR 把一句话按气泡宽度切成好几行，驿站名经常被拦腰截断
    /// （「…已到达白马尊」/「邸店，取件码为…」）。这里把明显是同一段的行拼回去：
    /// 上一行停在汉字/标点上就接住下一行，停在数字字母上（取件码、单号）就断句。
    static func mergeWrappedLines(_ text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        var out: [String] = []
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if let last = out.indices.last, shouldGlue(out[last], line) {
                out[last] += line
            } else {
                out.append(line)
            }
        }
        return out.joined(separator: "\n")
    }

    private static func shouldGlue(_ previous: String, _ next: String) -> Bool {
        guard let tail = previous.last, next.first != nil else { return false }
        if "。！？!?…；;：:”」".contains(tail) { return false }
        // 停在数字/字母上，多半是取件码或运单号，断句更安全
        if tail.isASCII && (tail.isNumber || tail.isLetter) { return false }
        // 「信息」+「10690000」这种抬头和发送号码本来不是一句话，拼起来会被当成取件码
        if previous.count <= 4, next.prefix(4).allSatisfy({ $0.isASCII && $0.isNumber }) {
            return false
        }
        return true
    }

    /// Vision 对超长边很敏感，长边压到 2400 以内既够认字也够快
    private static func downscaled(_ image: UIImage, maxEdge: CGFloat = 2400) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxEdge, longest > 0 else { return image }
        let scale = maxEdge / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    private static func image(for asset: PHAsset) async throws -> UIImage {
        // requestImage 可能先回一张模糊图、再回高清图，这里只认第一张成功的结果
        final class Box: @unchecked Sendable {
            var settled = false
            let lock = NSLock()
            func claim() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if settled { return false }
                settled = true
                return true
            }
        }
        let box = Box()

        return try await withCheckedThrowingContinuation { cont in
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .none
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: options
            ) { image, _ in
                guard box.claim() else { return }
                if let image {
                    cont.resume(returning: image)
                } else {
                    cont.resume(throwing: Failure.noScreenshot)
                }
            }
        }
    }

    private static func recognize(in image: UIImage) async throws -> String {
        guard let cgImage = downscaled(image).cgImage else { throw Failure.emptyText }

        final class Box: @unchecked Sendable {
            var settled = false
            let lock = NSLock()
            func claim() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if settled { return false }
                settled = true
                return true
            }
        }
        let box = Box()

        return try await withCheckedThrowingContinuation { cont in
            let request = VNRecognizeTextRequest { request, error in
                guard box.claim() else { return }
                if let error {
                    cont.resume(throwing: error)
                    return
                }
                let lines = (request.results as? [VNRecognizedTextObservation])?
                    .compactMap { $0.topCandidates(1).first?.string } ?? []
                cont.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["zh-Hans", "en-US"]

            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
                } catch {
                    if box.claim() { cont.resume(throwing: error) }
                }
            }
        }
    }
}
