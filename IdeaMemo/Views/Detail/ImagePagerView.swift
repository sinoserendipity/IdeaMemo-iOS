import SwiftUI
import Photos
import UIKit

/// Identifies a full-screen image viewer presentation.
/// `dates` holds one caption per image (note viewers repeat the note date, the gallery passes
/// each picture's own timestamp).
struct ImageViewerTarget: Identifiable {
    let id = UUID()
    let images: [UIImage]
    let startIndex: Int
    let dates: [String]

    init(images: [UIImage], startIndex: Int, dateText: String) {
        self.images = images
        self.startIndex = startIndex
        self.dates = Array(repeating: dateText, count: images.count)
    }

    init(images: [UIImage], startIndex: Int, dates: [String]) {
        self.images = images
        self.startIndex = startIndex
        self.dates = dates
    }

    func dateText(at index: Int) -> String {
        if index >= 0 && index < dates.count {
            return dates[index]
        }
        return dates.first ?? ""
    }
}

/// Inline image carousel for the note detail page: the container height follows the first
/// image's aspect ratio (clamped 0.7...2.0), pages horizontally, shows `1 / N`, and opens
/// a full-screen viewer on tap.
struct NoteImagePager: View {
    let images: [UIImage]
    var dateText: String

    @State private var index = 0
    @State private var viewerTarget: ImageViewerTarget?

    private var containerAspect: CGFloat {
        guard let first = images.first, first.size.height > 0 else { return 1 }
        let ratio = first.size.width / first.size.height
        return min(max(ratio, 0.7), 2.0)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $index) {
                ForEach(images.indices, id: \.self) { i in
                    GeometryReader { geo in
                        Image(uiImage: images[i])
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .contentShape(Rectangle())
                            .onTapGesture {
                                viewerTarget = ImageViewerTarget(
                                    images: images,
                                    startIndex: i,
                                    dateText: dateText
                                )
                            }
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .aspectRatio(containerAspect, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            if images.count > 1 {
                Text("\(index + 1) / \(images.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Capsule())
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
            }
        }
        .fullScreenCover(item: $viewerTarget) { target in
            ImageViewer(target: target)
        }
    }
}

/// Full-screen black image viewer with paging, counter, date label and "save to album".
struct ImageViewer: View {
    let target: ImageViewerTarget

    @Environment(\.dismiss) private var dismiss
    @State private var index: Int
    @State private var isSaving = false
    @State private var toast: String?

    init(target: ImageViewerTarget) {
        self.target = target
        _index = State(initialValue: target.startIndex)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $index) {
                ForEach(target.images.indices, id: \.self) { i in
                    Image(uiImage: target.images[i])
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(Color.black.opacity(0.45))
                            .clipShape(Circle())
                    }
                    Spacer()
                    if target.images.count > 1 {
                        Text("\(index + 1)/\(target.images.count)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.45))
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()

                HStack {
                    Text(target.dateText(at: index))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    Button {
                        saveCurrent()
                    } label: {
                        HStack(spacing: 6) {
                            if isSaving {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: "square.and.arrow.down")
                            }
                            Text("保存到相册")
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.18))
                        .clipShape(Capsule())
                    }
                    .disabled(isSaving)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }

            if let toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.75))
                        .clipShape(Capsule())
                        .padding(.bottom, 78)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast)
    }

    private func saveCurrent() {
        guard target.images.indices.contains(index), !isSaving else { return }
        let image = target.images[index]
        isSaving = true
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    isSaving = false
                    showToast("没有相册写入权限，请在系统设置中允许")
                }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { success, error in
                Task { @MainActor in
                    isSaving = false
                    if success {
                        showToast("已保存到相册")
                    } else {
                        showToast(Lf("保存失败：%@", error?.localizedDescription ?? L("未知错误")))
                    }
                }
            }
        }
    }

    private func showToast(_ text: String) {
        let message = L(text)
        toast = message
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if toast == message {
                toast = nil
            }
        }
    }
}
