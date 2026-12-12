import SwiftUI

/// Profil public d'un utilisateur, en lecture seule : avis, tier lists, collection selon ses choix.
struct PublicProfileView: View {
    private enum Section: String, Hashable { case reviews = "Avis", tierLists = "Tier lists", collection = "Collection" }

    let handle: String
    @Environment(Session.self) private var session
    @Environment(Profile.self) private var me
    @Environment(\.dismiss) private var dismiss
    @State private var profile: PublicProfile?
    @State private var error: APIError?
    @State private var section = Section.reviews
    @State private var reporting: ReportTarget?
    @State private var confirmsBlock = false
    @State private var notice: String?

    private var isMine: Bool { me.handle == handle }

    private var sections: [Section] {
        guard let profile else { return [] }
        return [
            profile.reviews == nil ? nil : .reviews,
            profile.tierLists == nil ? nil : .tierLists,
            profile.collection == nil ? nil : .collection,
        ].compactMap(\.self)
    }

    var body: some View {
        Screen("@\(handle)", isPushed: true) {
            if let profile {
                HStack(alignment: .center) {
                    Text("Sur Collessio depuis \(profile.memberSince.formatted(.dateTime.month(.wide).year()))")
                        .textStyle(.caption, color: .textSecondary)
                    Spacer()
                    menu
                }
                if sections.count > 1 {
                    SegmentedChoice(options: sections.map { ($0, $0.rawValue) }, selection: $section)
                }
            }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let profile {
                        content(profile)
                    } else if let error {
                        if error == .notFound {
                            EmptyState(
                                icon: "person.crop.circle.badge.questionmark",
                                title: "Profil introuvable",
                                message: "Ce profil n'existe pas, n'est pas public, ou n'est plus visible pour toi."
                            )
                        } else {
                            LoadFailure(message: error.localizedDescription) { Task { await load() } }
                        }
                    } else {
                        ProgressView().tint(.textSecondary).frame(maxWidth: .infinity).padding(24)
                    }
                }
                .padding(.horizontal, Spacing.gutter)
                .padding(.bottom, Spacing.gutter)
            }
        }
        .task { await load() }
        .sheet(item: $reporting) { target in
            ReportSheet(target: target) { notice = "Merci. La modération examine ce signalement sous 24 heures." }
        }
        .alert("Bloquer @\(handle) ?", isPresented: $confirmsBlock) {
            Button("Bloquer", role: .destructive) { Task { await block() } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Vous ne verrez plus vos profils l'un l'autre dans l'app. Tu peux débloquer dans Réglages → Profil et confidentialité.")
        }
        .alert(notice ?? "", isPresented: Binding { notice != nil } set: { if !$0 { notice = nil } }) {
            Button("OK") {}
        }
    }

    private var menu: some View {
        Menu {
            if let url = Site.profile(handle) {
                ShareLink("Partager le profil", item: url)
            }
            if !isMine {
                Button("Signaler le profil", systemImage: "flag") {
                    report(ReportTarget(handle: handle, kind: .profile, title: "le profil de @\(handle)"))
                }
                Button("Signaler le pseudo", systemImage: "at") {
                    report(ReportTarget(handle: handle, kind: .handle, title: "le pseudo @\(handle)"))
                }
                Button("Bloquer @\(handle)", systemImage: "hand.raised", role: .destructive) {
                    if session.requireAccount("Connecte-toi pour bloquer @\(handle).") { confirmsBlock = true }
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 22))
                .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                .contentShape(.rect)
        }
        .accessibilityLabel("Actions sur le profil")
    }

    @ViewBuilder private func content(_ profile: PublicProfile) -> some View {
        if sections.isEmpty {
            EmptyState(icon: "person.crop.circle", title: "Rien à montrer", message: "@\(handle) ne partage rien pour l'instant.")
        } else {
            switch sections.contains(section) ? section : sections[0] {
            case .reviews: reviews(profile)
            case .tierLists: tierLists(profile.tierLists ?? [])
            case .collection: collection(profile.collection ?? [])
            }
        }
    }

    // MARK: Avis

    @ViewBuilder private func reviews(_ profile: PublicProfile) -> some View {
        let reviews = profile.reviews ?? []
        if reviews.isEmpty {
            EmptyState(icon: "star", title: "Aucun avis", message: "@\(handle) n'a encore noté aucun jeu.")
        } else {
            if let top = profile.top, !top.isEmpty {
                header("Son Top")
                ForEach(top) { row($0, leading: "\($0.topRank ?? 0)", showsText: false) }
            }
            header("Ses avis")
            ForEach(reviews) { row($0, leading: nil, showsText: true) }
        }
    }

    private func header(_ title: String) -> some View {
        Text(title).textStyle(.title).accessibilityAddTraits(.isHeader).padding(.top, 20).padding(.bottom, 4)
    }

    private func row(_ review: PublicProfile.PublicReview, leading: String?, showsText: Bool) -> some View {
        NavigationLink(value: review.game) {
            HStack(spacing: 14) {
                if let leading {
                    Text(leading)
                        .font(.custom("Manrope-ExtraBold", size: 22, relativeTo: .title2))
                        .foregroundStyle(Color.review)
                        .frame(minWidth: 30)
                }
                Cover(imageID: review.game.coverImageId, title: review.game.name).frame(width: 48).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(review.game.name).textStyle(.headline).lineLimit(2)
                    if showsText, !review.text.isEmpty {
                        Text(review.text).textStyle(.caption, color: .textSecondary)
                    }
                }
                Spacer(minLength: 8)
                ScoreBadge(score: review.score)
            }
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu { reportButton(.review, review.id, "l'avis sur \(review.game.name)") }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(review.game.name), \(review.score) sur \(Review.maxScore). \(showsText ? review.text : "")")
        .accessibilityActions { reportButton(.review, review.id, "l'avis sur \(review.game.name)") }
    }

    // MARK: Tier lists

    @ViewBuilder private func tierLists(_ lists: [PublicProfile.PublicTierList]) -> some View {
        if lists.isEmpty {
            EmptyState(icon: "square.stack.3d.up", title: "Aucune tier list", message: "@\(handle) n'en a pas encore créé.")
        } else {
            VStack(spacing: 16) {
                ForEach(lists) { list in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(list.title).textStyle(.headline).accessibilityAddTraits(.isHeader)
                            Spacer()
                            Menu {
                                reportButton(.tierlist, list.id, "la tier list « \(list.title) »")
                            } label: {
                                Image(systemName: "ellipsis")
                                    .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                                    .contentShape(.rect)
                            }
                            .accessibilityLabel("Actions sur la tier list")
                            .opacity(isMine ? 0 : 1)
                            .disabled(isMine)
                        }
                        ForEach(Array(list.tiers.enumerated()), id: \.offset) { index, tier in
                            HStack(alignment: .top, spacing: 6) {
                                Text(tier.name)
                                    .font(.custom("Manrope-ExtraBold", size: 15, relativeTo: .headline))
                                    .foregroundStyle(Color.onAccent)
                                    .multilineTextAlignment(.center)
                                    .minimumScaleFactor(0.6)
                                    .padding(4)
                                    .frame(width: 52)
                                    .frame(minHeight: 72)
                                    .background(tierColors[index % tierColors.count], in: .rect(cornerRadius: 8))
                                FlowLayout(spacing: 6) {
                                    ForEach(tier.games, id: \.id) { game in
                                        NavigationLink(value: game) {
                                            Cover(imageID: game.coverImageId, title: game.name, radius: 5).frame(width: 48)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(game.name)
                                    }
                                }
                                .padding(6)
                                .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
                                .background(Color.background, in: .rect(cornerRadius: 8))
                            }
                            .accessibilityElement(children: .contain)
                            .accessibilityLabel("Rang \(tier.name)")
                        }
                    }
                    .padding(12)
                    .background(Color.surface, in: .rect(cornerRadius: Radius.card))
                }
            }
            .padding(.top, 12)
        }
    }

    // MARK: Collection

    @ViewBuilder private func collection(_ items: [PublicProfile.Item]) -> some View {
        if items.isEmpty {
            EmptyState(icon: "books.vertical", title: "Collection vide", message: "@\(handle) n'a pas encore ajouté de jeu.")
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 12)], alignment: .leading, spacing: 14) {
                ForEach(items, id: \.self) { item in
                    NavigationLink(value: item.game) {
                        VStack(alignment: .leading, spacing: 4) {
                            Cover(imageID: item.game.coverImageId, title: item.game.name)
                            Text(item.game.name).textStyle(.caption).lineLimit(2, reservesSpace: true)
                            Text(item.platform.shortName).textStyle(.caption, color: .textSecondary).lineLimit(1)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 12)
        }
    }

    // MARK: Actions

    @ViewBuilder private func reportButton(_ kind: ReportKind, _ id: UUID, _ title: String) -> some View {
        if !isMine {
            Button("Signaler", systemImage: "flag") {
                report(ReportTarget(handle: handle, kind: kind, objectID: id, title: title))
            }
        }
    }

    /// Un signalement vient toujours d'un compte.
    private func report(_ target: ReportTarget) {
        if session.requireAccount("Connecte-toi pour signaler un contenu.") { reporting = target }
    }

    private func load() async {
        error = nil
        do {
            let loaded = try await session.api.publicProfile(handle)
            profile = loaded
        } catch let failure as APIError {
            error = failure
        } catch {}
    }

    private func block() async {
        do {
            try await session.api.block(handle)
            dismiss()
        } catch {
            notice = error.localizedDescription
        }
    }
}

/// Ce qu'on signale.
struct ReportTarget: Identifiable {
    let handle: String
    let kind: ReportKind
    var objectID: UUID?
    /// « le profil de @luna », « l'avis sur Zelda »…
    let title: String
    var id: String { "\(kind.rawValue)-\(handle)-\(objectID?.uuidString ?? "")" }
}

/// Motif du signalement, puis envoi.
struct ReportSheet: View {
    let target: ReportTarget
    var onSent: () -> Void = {}
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var reason: ReportReason?
    @State private var details = ""
    @State private var submission = Submission()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Signaler").textStyle(.title).accessibilityAddTraits(.isHeader)
                    Text("Tu signales \(target.title). La personne ne saura pas que c'est toi.")
                        .textStyle(.body, color: .textSecondary)
                }
                VStack(spacing: 0) {
                    ForEach(ReportReason.allCases) { option in
                        Button { reason = option } label: {
                            HStack {
                                Text(option.label).textStyle(.headline)
                                Spacer()
                                Image(systemName: reason == option ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(reason == option ? Color.collection : .textSecondary)
                            }
                            .frame(minHeight: 50)
                            .contentShape(.rect)
                            .overlay(alignment: .bottom) { Rectangle().fill(Color.separatorLine).frame(height: 1) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(reason == option ? .isSelected : [])
                    }
                }
                FormField(label: "Précisions (facultatif)") {
                    TextField("", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                        .padding(.vertical, 12)
                        .onChange(of: details) { details = String(details.prefix(500)) }
                }
                if let error = submission.error { Text(error).textStyle(.body, color: .wish) }
            }
            .padding(Spacing.gutter)
            .padding(.top, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            Button("Envoyer le signalement", action: send)
                .buttonStyle(FilledButtonStyle())
                .disabled(reason == nil || submission.isSending)
                .padding(.horizontal, Spacing.gutter)
                .padding(.vertical, 12)
                .background(Color.background)
        }
        .presentationBackground(Color.background)
        .presentationDragIndicator(.visible)
    }

    private func send() {
        guard let reason else { return }
        let request = ReportRequest(
            handle: target.handle, kind: target.kind, objectId: target.objectID, reason: reason,
            details: details.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        submission.run {
            try await session.api.report(request)
            onSent()
            dismiss()
        }
    }
}
