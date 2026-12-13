import AppKit
import GlintCore
import SwiftUI

struct OnboardingView: View {
    let model: OnboardingModel

    static let size = CGSize(width: 600, height: 540)

    var body: some View {
        VStack(spacing: 0) {
            ZStack { stage.id(model.step).transition(.outThenIn) }
                .frame(height: 300)
            ZStack {
                VStack(spacing: 8) {
                    Text(model.title)
                        .font(.system(size: 28, weight: .bold))
                    Text(model.line)
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .id(model.title + model.line)
                .transition(.outThenIn)
            }
            .padding(.top, 14)
            ZStack { accessory.id(model.step).transition(.outThenIn) }
                .padding(.top, 18)
            Spacer(minLength: 0)
            footer
        }
        .padding(.top, 30)
        .padding([.horizontal, .bottom], 24)
        .frame(width: Self.size.width, height: Self.size.height)
        .ignoresSafeArea()
        .tint(Accent.color)
    }

    @ViewBuilder private var stage: some View {
        switch model.step {
        case .welcome:
            IrisAperture()
        case .permission:
            PermissionDemo(granted: model.permission.isGranted)
                .onAppear { model.refreshPermission() }
                .task {
                    while !Task.isCancelled, !model.permission.isGranted {
                        try? await Task.sleep(for: .seconds(1))
                        model.refreshPermission()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.refreshPermission()
                }
        case .shortcut:
            if let binding = model.captureBinding {
                ShortcutDemo(keys: binding.keyCaps, done: model.hasCaptured)
            } else {
                MenuBarDemo(bindings: model.preferences.hotkeys, chosen: .captureArea)
            }
        case .bubble:
            BubbleDemo()
        case .ready:
            MenuBarDemo(bindings: model.preferences.hotkeys)
        }
    }

    @ViewBuilder private var accessory: some View {
        @Bindable var preferences = model.preferences
        switch model.step {
        case .bubble:
            Toggle("Show capture bubble", isOn: $preferences.showCaptureBubble)
                .toggleStyle(.switch)
        case .ready:
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .foregroundStyle(.secondary)
                Text(SaveFolderPanel.shortName(of: preferences.saveFolder))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(preferences.saveFolder.path(percentEncoded: false))
                Button("Change…") { SaveFolderPanel.choose(for: preferences) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Accent.text)
            }
            .font(.system(size: 13))
        default:
            EmptyView()
        }
    }

    private var footer: some View {
        HStack {
            Button("Back") { model.back() }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .padding(.leading, 12)
                .opacity(model.step == .welcome ? 0 : 1)
                .disabled(model.step == .welcome)
                .frame(width: 150, alignment: .leading)
            Spacer()
            ProgressDots(step: model.step)
            Spacer()
            ZStack(alignment: .trailing) {
                if let title = model.primaryTitle {
                    Button { model.primary() } label: {
                        ZStack { Text(title).id(title).transition(.outThenIn) }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Accent.onFill)
                            .frame(minWidth: 92, minHeight: 34)
                            .padding(.horizontal, 14)
                    }
                    .buttonStyle(SolidCapsule())
                    .keyboardShortcut(.defaultAction)
                    .transition(.outThenIn)
                } else {
                    Button("Skip") { model.advance() }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 12)
                        .transition(.outThenIn)
                }
            }
            .frame(width: 150, height: 40, alignment: .trailing)
        }
        .controlSize(.large)
    }
}

/// A solid accent capsule. Prominent and glass button styles grey out while Glint is inactive,
/// which happens whenever the person is over in System Settings or captured from another app,
/// and that reads as disabled.
private struct SolidCapsule: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.tint, in: .capsule)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(.capsule)
    }
}

private struct ProgressDots: View {
    let step: OnboardingStep

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingStep.allCases, id: \.self) { dot in
                Capsule()
                    .fill(dot == step ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary))
                    .frame(width: dot == step ? 18 : 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count)")
    }
}

extension AnyTransition {
    /// The old view leaves before the new one arrives, so swapped text never sits on top of
    /// itself. Callers wrap the swapped view in a ZStack so both share one slot.
    @MainActor static var outThenIn: AnyTransition {
        let removal = AnyTransition.opacity.animation(.easeOut(duration: 0.1))
        let arrival = Motion.reduceMotion ? AnyTransition.opacity : .opacity.combined(with: .offset(y: 6))
        return .asymmetric(insertion: arrival.animation(Motion.standard.delay(0.1)), removal: removal)
    }
}
