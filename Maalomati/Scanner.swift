import PhotosUI
import SwiftUI
import UIKit
import Vision
import VisionKit

// MARK: reading the text

enum CardReader {
    /// Rows of text, top to bottom; pieces on the same line are joined right to left.
    static func recognize(_ image: UIImage) async -> [String] {
        await recognizeBoth(image).rtl
    }

    /// The same rows twice: pieces joined right to left (Arabic labels) and left to right (passport lower lines, English).
    static func recognizeBoth(_ image: UIImage) async -> (rtl: [String], ltr: [String]) {
        guard let cgImage = image.cgImage else { return ([], []) }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = false
                let wanted = ["ar-SA", "en-US"]
                let supported = (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
                request.recognitionLanguages = wanted.filter { supported.contains($0) }
                let handler = VNImageRequestHandler(cgImage: cgImage, orientation: image.cgOrientation)
                try? handler.perform([request])
                let items: [(String, CGRect)] = (request.results ?? []).compactMap { obs in
                    guard let text = obs.topCandidates(1).first?.string else { return nil }
                    return (text, obs.boundingBox)
                }
                continuation.resume(returning: (groupRows(items), groupRows(items, rightToLeft: false)))
            }
        }
    }

    static func groupRows(_ items: [(String, CGRect)], rightToLeft: Bool = true) -> [String] {
        var rows: [[(String, CGRect)]] = []
        for item in items.sorted(by: { $0.1.midY > $1.1.midY }) {
            if let index = rows.firstIndex(where: { row in
                let ref = row[0].1
                return abs(ref.midY - item.1.midY) < max(ref.height, item.1.height) * 0.55
            }) {
                rows[index].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows.map { row in
            row.sorted { rightToLeft ? $0.1.minX > $1.1.minX : $0.1.minX < $1.1.minX }.map(\.0).joined(separator: " ")
        }
    }

    static func face(in image: UIImage) async -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNDetectFaceRectanglesRequest()
                let handler = VNImageRequestHandler(cgImage: cgImage, orientation: image.cgOrientation)
                try? handler.perform([request])
                guard let face = (request.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }) else {
                    continuation.resume(returning: nil)
                    return
                }
                let upright = image.uprightCGImage() ?? cgImage
                let w = CGFloat(upright.width), h = CGFloat(upright.height)
                let box = face.boundingBox
                let faceRect = CGRect(x: box.minX * w, y: (1 - box.maxY) * h, width: box.width * w, height: box.height * h)
                let cropW = faceRect.width * 1.9
                let cropH = cropW * 4 / 3
                var crop = CGRect(x: faceRect.midX - cropW / 2, y: faceRect.midY - cropH * 0.45, width: cropW, height: cropH)
                crop = crop.intersection(CGRect(x: 0, y: 0, width: w, height: h))
                guard !crop.isNull, let cut = upright.cropping(to: crop) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: UIImage(cgImage: cut))
            }
        }
    }

    /// `passportOnly`: the picture is a passport page (the passport's own page), so it is read as one even without its lower lines.
    static func read(_ image: UIImage, passportOnly: Bool = false) async -> ScanResult {
        let both = await recognizeBoth(image)
        let rows = both.rtl
        var result = CardParser.parse(rows)
        let passport = PassportParser.parse(rows, ltrRows: both.ltr)
        let isCard = CardParser.parseTD1(rows) != nil || CardParser.parseTD1(both.ltr) != nil
        if (passport.fromMRZ && !isCard) || (passportOnly && !passport.isEmpty) {
            // a passport page: keep only the person's details from the printed text, the rest comes from the passport
            var page = ScanResult()
            page.civilId = result.civilId
            page.firstName = result.firstName; page.secondName = result.secondName
            page.thirdName = result.thirdName; page.lastName = result.lastName; page.fullName = result.fullName
            page.nationality = passport.nationality.isEmpty ? result.nationality : passport.nationality
            page.gender = passport.gender.isEmpty ? result.gender : passport.gender
            page.birthDate = passport.birthDate ?? result.birthDate
            page.nameEnglish = passport.nameEnglish
            page.passport = passport
            result = page
        }
        if !result.civilId.isEmpty || !result.fullName.isEmpty || result.passport != nil, let face = await face(in: image) {
            result.face = face
        }
        return result
    }
}

extension UIImage {
    var cgOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }

    func uprightCGImage() -> CGImage? {
        if imageOrientation == .up { return cgImage }
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in draw(in: CGRect(origin: .zero, size: size)) }.cgImage
    }
}

// MARK: screen

struct DocumentCamera: UIViewControllerRepresentable {
    let onDone: ([UIImage]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onDone: ([UIImage]) -> Void
        init(onDone: @escaping ([UIImage]) -> Void) { self.onDone = onDone }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            onDone((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onDone([]) }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { onDone([]) }
    }
}

struct CardScannerView: View {
    var passport = false  // opened from the passport page
    let onApply: (ScanResult) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showCamera = false
    @State private var items: [PhotosPickerItem] = []
    @State private var reading = false
    @State private var result: ScanResult?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    CardBox(padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label(passport ? "قراءة جواز السفر" : "قراءة البطاقة المدنية", systemImage: "camera.viewfinder").font(.headline).foregroundStyle(Theme.accentText)
                            Text(passport
                                 ? "صوّر صفحة البيانات في الجواز (صفحة الصورة) كاملة مع السطرين السفليين. إذا كان تاريخ الإصدار في صفحة أخرى صوّرها معها في نفس المرة. القراءة تتم على الجهاز فقط، ولا يُحفظ شيء حتى تراجع البيانات وتضغط حفظ."
                                 : "صوّر الوجه الأمامي ثم الخلفي في نفس المرة، أو صفحة بيانات الجواز. القراءة تتم على الجهاز فقط، ولا يُحفظ شيء حتى تراجع البيانات وتضغط حفظ.")
                                .font(.system(size: 13)).foregroundStyle(Theme.muted)
                            if VNDocumentCameraViewController.isSupported {
                                BigButton(title: "فتح الكاميرا", icon: "camera") { showCamera = true }
                            }
                            PhotosPicker(selection: $items, maxSelectionCount: 3, matching: .images) {
                                Label("اختيار صور من الألبوم", systemImage: "photo.on.rectangle")
                                    .font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity).padding(12)
                                    .background(Theme.glass).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                    }
                    if reading {
                        HStack { ProgressView().tint(Theme.accentText); Text("جارٍ القراءة…").foregroundStyle(Theme.muted) }
                    }
                    if let result {
                        if passport ? (result.passport?.isEmpty ?? true) : result.summary.isEmpty {
                            Text("ما قدرت أقرأ بيانات من الصورة. جرّب صورة أوضح بإضاءة أفضل.").foregroundStyle(Theme.warning)
                        } else {
                            if let face = result.face {
                                Image(uiImage: face).resizable().scaledToFit().frame(height: 120)
                                    .clipShape(RoundedRectangle(cornerRadius: 12)).frame(maxWidth: .infinity)
                            }
                            if !result.personSummary.isEmpty && !passport {
                                InfoSection(title: "ما تمت قراءته", icon: "text.viewfinder", rows: result.personSummary.map { ($0.0, $0.1, nil) })
                            }
                            if let page = result.passport, !page.summary.isEmpty {
                                InfoSection(title: "بيانات الجواز", icon: DocKind.passport.icon, rows: page.summary.map { ($0.0, $0.1, nil) })
                                ForEach(page.notes, id: \.self) { note in
                                    Label(note, systemImage: "exclamationmark.triangle").font(.system(size: 13)).foregroundStyle(Theme.warning)
                                }
                            }
                            ForEach(result.notes, id: \.self) { note in
                                Label(note, systemImage: "exclamationmark.triangle").font(.system(size: 13)).foregroundStyle(Theme.warning)
                            }
                            BigButton(title: "تعبئة النموذج", icon: "square.and.arrow.down") {
                                onApply(result)
                                dismiss()
                            }
                        }
                    }
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle(passport ? "قراءة الجواز" : "قراءة البطاقة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .fullScreenCover(isPresented: $showCamera) {
                DocumentCamera { images in
                    showCamera = false
                    read(images)
                }
                .ignoresSafeArea()
            }
            .onChange(of: items) { picked in
                guard !picked.isEmpty else { return }
                Task {
                    var images: [UIImage] = []
                    for item in picked {
                        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { images.append(image) }
                    }
                    items = []
                    read(images)
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    private func read(_ images: [UIImage]) {
        guard !images.isEmpty else { return }
        reading = true
        result = nil
        Task {
            var merged = ScanResult()
            for image in images { merged.merge(await CardReader.read(image, passportOnly: passport)) }
            result = merged
            reading = false
        }
    }
}
