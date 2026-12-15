import SwiftUI

/// 左滑露出「删除」。
///
/// `List` 的 `swipeActions` 只对 List 里的行生效，而首页和「所有取件码」都是
/// ScrollView + 自绘玻璃卡片，所以这里自己接一份横向拖动：只吃横向位移，
/// 竖直方向原样留给滚动。
struct SwipeDeleteContainer<Content: View>: View {
    /// 卡片自身的圆角，删除按钮跟着它走，滑开时才不会露出方角
    var cornerRadius: CGFloat = 18
    var isOpen: Bool
    var onOpenChanged: (Bool) -> Void
    var onDelete: () -> Void
    @ViewBuilder var content: Content

    private let actionWidth: CGFloat = 86
    @State private var dragOffset: CGFloat = 0

    private var offset: CGFloat {
        let base = isOpen ? -actionWidth : 0
        return min(0, max(-actionWidth, base + dragOffset))
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(action: onDelete) {
                VStack(spacing: 4) {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text("删除")
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(.white)
                .frame(width: actionWidth)
                .frame(maxHeight: .infinity)
                .background(
                    Color(red: 0.93, green: 0.26, blue: 0.30),
                    in: .rect(cornerRadius: cornerRadius, style: .continuous)
                )
            }
            .buttonStyle(.plain)
            .opacity(isOpen || dragOffset < -6 ? 1 : 0)
            .allowsHitTesting(isOpen)

            content
                .offset(x: offset)
                .simultaneousGesture(dragGesture)
        }
        .clipped()
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: isOpen)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                let dx = value.translation.width
                // 竖着划就交给 ScrollView，别把滚动抢过来
                guard abs(dx) > abs(value.translation.height) else { return }
                // 收起状态下只认左滑
                guard isOpen || dx < 0 else { return }
                dragOffset = dx
            }
            .onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > abs(value.translation.height) else {
                    dragOffset = 0
                    return
                }
                let base = isOpen ? -actionWidth : 0
                let shouldOpen = base + dx < -actionWidth * 0.45
                if shouldOpen != isOpen {
                    onOpenChanged(shouldOpen)
                }
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    dragOffset = 0
                }
            }
    }
}
