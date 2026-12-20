import SwiftUI

/// This is a local walkthrough, deliberately independent of the user's personal SwiftData store.
struct AccountExperience: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(NestLocal.key("nest.walkthrough.signedIn")) private var signedIn = false
    @AppStorage(NestLocal.key("nest.walkthrough.nickname")) private var nickname = "栖栖"
    @State private var name = ""
    @State private var deleting = false
    @State private var editing = false
    @State private var register = false
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image("ProfileAvatar").resizable().scaledToFit().frame(height: 128)
                Text(signedIn ? nickname : "继续使用灵爪收纳").font(.title.bold())
                Label("演示模式 · 仅保存在本机", systemImage: "iphone").font(.subheadline).foregroundStyle(NestStyle.muted)
                if signedIn {
                    VStack(spacing: 0) {
                        Button("修改演示昵称", systemImage: "pencil") { name = nickname; editing = true }
                            .frame(maxWidth: .infinity, minHeight: 52)
                        Divider()
                        NavigationLink { SimulatedSync() } label: {
                            Label("同步与离线", systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity, minHeight: 52)
                        }.accessibilityIdentifier("mock-sync")
                    }.padding(.horizontal, 16).nestPaperSurface()
                    Button("退出演示账号") { signedIn = false }.buttonStyle(NestSecondaryButton())
                    Button("删除演示账号", role: .destructive) { deleting = true }.frame(minHeight: 44)
                } else {
                    Picker("账号操作", selection: $register) {
                        Text("登录").tag(false)
                        Text("注册").tag(true)
                    }.pickerStyle(.segmented)
                    if register {
                        TextField("演示昵称", text: $name).padding(16).nestPaperSurface()
                    }
                    Button(register ? "模拟注册" : "模拟登录") {
                        if register { nickname = cleanName }
                        signedIn = true
                    }.buttonStyle(NestPrimaryButton()).disabled(register && cleanName.isEmpty)
                        .accessibilityIdentifier("mock-signin")
                    Button("继续本机使用") { dismiss() }.buttonStyle(NestSecondaryButton())
                }
                Text("这里使用独立的示例账号和示例数据。不会创建真实账号，也不会上传或替换本机记录。")
                    .font(.footnote).foregroundStyle(NestStyle.muted)
            }.padding(22).multilineTextAlignment(.center)
        }.background { NestWarmBackdrop() }.navigationTitle(signedIn ? "账号管理" : "登录与注册").navigationBarTitleDisplayMode(.inline)
            .alert("修改昵称", isPresented: $editing) {
                TextField("昵称", text: $name)
                Button("保存") { nickname = cleanName }.disabled(cleanName.isEmpty)
                Button("取消", role: .cancel) {}
            }
            .confirmationDialog("清除演示账号信息？", isPresented: $deleting, titleVisibility: .visible) {
                Button("确认删除", role: .destructive) { signedIn = false; nickname = "栖栖"; name = ""; register = false }
                Button("取消", role: .cancel) {}
            } message: { Text("本机空间、照片和物品都将保留。") }
    }
    private var cleanName: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30)) }
}

private struct SimulatedSync: View {
    @State private var offline = false
    @State private var result = "等待模拟同步"
    @State private var conflicted = false
    @State private var resolution: String?
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: offline ? "icloud.slash" : "icloud").font(.system(size: 62)).foregroundStyle(NestStyle.moss)
                    .padding(.top, 36)
                Text(result).font(.title2.bold()).multilineTextAlignment(.center)
                Toggle("模拟离线", isOn: $offline).padding(16).nestPaperSurface()
                    .onChange(of: offline) { _, value in result = value ? "离线，稍后重试" : "可以重试同步" }
                Button(offline ? "重试" : "模拟同步") {
                    result = offline ? "仍处于模拟离线状态" : "示例数据已对齐"
                }.buttonStyle(NestPrimaryButton()).accessibilityIdentifier("mock-sync-now")
                Button("查看冲突示例", systemImage: "arrow.triangle.branch") { conflicted = true }
                    .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("mock-conflict")
                if let resolution { Text("示例保留了「\(resolution)」").font(.headline) }
                Text("仅演示状态变化，未连接云端。").font(.footnote).foregroundStyle(NestStyle.muted)
            }.padding(22).foregroundStyle(NestStyle.ink)
        }.background { NestWarmBackdrop() }.navigationTitle("同步与离线").navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $conflicted) {
                ConflictExample { value in resolution = value; conflicted = false }
            }
    }
}

private struct ConflictExample: View {
    var finish: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var local = true
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ModelIllustration(name: "Item-headphones").frame(height: 152)
                Text("无线耳机放在哪里？").font(.title2.bold())
                Text("两台示例设备记下了不同的位置。").font(.subheadline).foregroundStyle(NestStyle.muted)
                version(true, "本机示例", "书桌上抽屉")
                version(false, "另一台设备示例", "床头柜")
                Button("确认保留") { finish(local ? "书桌上抽屉" : "床头柜") }
                    .buttonStyle(NestPrimaryButton()).accessibilityIdentifier("resolve-example")
                Button("暂不处理") { dismiss() }.buttonStyle(NestSecondaryButton())
            }.padding(22).foregroundStyle(NestStyle.ink)
        }.background { NestWarmBackdrop() }.navigationTitle("冲突处理演示").navigationBarTitleDisplayMode(.inline)
    }
    private func version(_ value: Bool, _ title: String, _ location: String) -> some View {
        Button { local = value } label: {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.subheadline).foregroundStyle(NestStyle.muted)
                    Text(location).font(.headline)
                }
                Spacer()
                Image(systemName: local == value ? "checkmark.circle.fill" : "circle")
            }.padding(16).nestPaperSurface()
        }.buttonStyle(NestSpringButton()).accessibilityAddTraits(local == value ? .isSelected : [])
    }
}
