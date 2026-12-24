//
//  LCGuoStoreView.swift
//  guo 专版：GitHub 软件商城，列出指定仓库 Release 里的 IPA，一键下载安装
//

import SwiftUI

struct GuoStoreItem: Identifiable {
    let id = UUID()
    let repo: String
    let appName: String
    let version: String
    let assetName: String
    let sizeMB: Double
    let downloadURL: URL
    let publishedAt: String
}

struct LCGuoStoreView: View {
    @EnvironmentObject var sharedModel: SharedModel
    @State private var items: [GuoStoreItem] = []
    @State private var loading = false
    @State private var errorText: String?
    @State private var newRepo = ""
    @State private var loadSeq = 0
    @AppStorage("GuoStoreRepos") private var reposRaw: String =
        "qq1026496872-cmyk/photo-inbox"

    private var repos: [String] {
        reposRaw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        NavigationView {
            List {
                Section {
                    ForEach(items) { item in
                        HStack(spacing: 12) {
                            Image(systemName: "app.badge.fill")
                                .font(.system(size: 34))
                                .foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.appName).font(.headline)
                                Text("\(item.version) · \(String(format: "%.1f", item.sizeMB)) MB")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Text(item.repo).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("安装") {
                                sharedModel.selectedTab = .apps
                                let url = item.downloadURL
                                Task {
                                    try? await Task.sleep(nanoseconds: 300_000_000)
                                    NotificationCenter.default.post(
                                        name: NSNotification.InstallAppNotification,
                                        object: ["url": url])
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.vertical, 4)
                    }
                    if items.isEmpty && !loading {
                        Text(errorText ?? "暂无可安装的 IPA。仓库需要在 GitHub Release 里挂 .ipa 文件。")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("我的软件")
                } footer: {
                    Text("点安装后自动下载、安装并强制重签，装好直接能用。")
                }

                Section("软件来源仓库") {
                    ForEach(repos, id: \.self) { repo in
                        Text(repo)
                    }
                    .onDelete { offsets in
                        var list = repos
                        list.remove(atOffsets: offsets)
                        reposRaw = list.joined(separator: ",")
                        Task { await load() }
                    }
                    HStack {
                        TextField("owner/repo", text: $newRepo)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                        Button("添加") {
                            let r = newRepo.trimmingCharacters(in: .whitespaces)
                            guard r.contains("/") else { return }
                            reposRaw = (repos + [r]).joined(separator: ",")
                            newRepo = ""
                            Task { await load() }
                        }
                    }
                }
            }
            .navigationTitle("软件商城")
            .toolbar {
                Button {
                    Task { await load() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .overlay {
                if loading { ProgressView("加载中…") }
            }
            .task { await load() }
            .refreshable { await load() }
        }
        .navigationViewStyle(.stack)
    }

    private func load() async {
        loadSeq += 1
        let seq = loadSeq
        loading = true
        defer { loading = false }
        var result: [GuoStoreItem] = []
        var errors: [String] = []
        for repo in repos {
            guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases?per_page=10") else { continue }
            var request = URLRequest(url: url)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 200 else {
                    let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                    let msg = obj?["message"] as? String ?? "HTTP \(status)"
                    errors.append("\(repo): \(msg)")
                    continue
                }
                let releases = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
                for release in releases {
                    let tag = release["tag_name"] as? String ?? ""
                    let published = release["published_at"] as? String ?? ""
                    let assets = release["assets"] as? [[String: Any]] ?? []
                    for asset in assets {
                        guard let name = asset["name"] as? String,
                              name.lowercased().hasSuffix(".ipa"),
                              let dl = asset["browser_download_url"] as? String,
                              let dlURL = URL(string: dl) else { continue }
                        let size = (asset["size"] as? NSNumber)?.doubleValue ?? 0
                        result.append(GuoStoreItem(
                            repo: repo,
                            appName: repo.split(separator: "/").last.map(String.init) ?? repo,
                            version: tag,
                            assetName: name,
                            sizeMB: size / 1048576,
                            downloadURL: dlURL,
                            publishedAt: published))
                    }
                }
            } catch {
                errors.append("\(repo): \(error.localizedDescription)")
            }
        }
        guard seq == loadSeq else { return }
        items = result.sorted { $0.publishedAt > $1.publishedAt }
        errorText = errors.isEmpty ? nil : errors.joined(separator: "\n")
    }
}
