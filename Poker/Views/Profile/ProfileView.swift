import SwiftUI

struct ProfileView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        FeaturePlaceholderView(
                            title: "登录 / 注册",
                            subtitle: "登录后可同步个人战绩与多端大富翁数据。",
                            systemImage: "person.crop.circle.fill",
                            tint: .accentColor
                        )
                    } label: {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(Color.accentColor.opacity(0.14))
                                    .frame(width: 52, height: 52)

                                Image(systemName: "person.fill")
                                    .font(.title2.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text("点击登录")
                                    .font(.headline)
                                    .foregroundStyle(.primary)

                                Text("登录后同步云端战绩与偏好设置")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }

                Section {
                    NavigationLink {
                        FeaturePlaceholderView(
                            title: "升级 Pro 会员",
                            subtitle: "解锁高级胜率模拟、更多实用工具与专属统计。",
                            systemImage: "crown.fill",
                            tint: .orange
                        )
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("升级 Pro 会员")
                                    .foregroundStyle(.primary)
                                Text("解锁高级统计与实用工具")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "crown.fill")
                                .foregroundStyle(.orange)
                        }
                    }
                } header: {
                    Text("会员服务")
                }

                Section {
                    NavigationLink {
                        FeaturePlaceholderView(
                            title: "联系我们",
                            subtitle: "遇到问题或有新功能想法，欢迎随时向我们反馈。",
                            systemImage: "envelope.fill",
                            tint: .blue
                        )
                    } label: {
                        Label("联系我们", systemImage: "envelope")
                    }

                    NavigationLink {
                        FeaturePlaceholderView(
                            title: "给 App 评分",
                            subtitle: "喜欢大富翁EV+的话，欢迎在 App Store 给我们留下好评。",
                            systemImage: "star.fill",
                            tint: .yellow
                        )
                    } label: {
                        Label("给 App 评分", systemImage: "star")
                    }
                } header: {
                    Text("支持与反馈")
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #else
            .listStyle(.inset)
            #endif
            .pokerPageNavigationBar(title: "我的") {
                EmptyView()
            }
        }
    }
}
