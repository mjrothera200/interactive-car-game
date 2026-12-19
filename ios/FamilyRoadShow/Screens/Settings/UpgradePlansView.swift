import SwiftUI

/// The upgrade paywall — reachable from Settings' "Add or Change Plans"
/// row and from `StoryLibraryView` when every paid story type the reader
/// owns has used up its stories for the period. This is the one
/// marketing surface for every paid plan, so every number and word on it
/// should earn its place in convincing a reader to add one — see
/// `PlanCatalog` for the numbers themselves; nothing here is hardcoded
/// separately from that catalog.
///
/// **Plans stack** — this is a multi-select shop, not a single-select
/// picker. Each card shows "Add" until owned, then "Owned" (disabled);
/// there's no way to switch OFF an owned plan here, since a real
/// purchase is cancelled through the App Store's own subscription
/// management, not in-app. A reader can own several cards at once, and
/// each one's entitlement adds to the pools shown in Settings rather
/// than replacing another card's.
struct UpgradePlansView: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.dismiss) private var dismiss

    @State private var purchasingPlanID: PlanID?
    @State private var errorMessage: String?

    /// Every paid plan shares these — called out once, above the plan
    /// cards, rather than repeated on each one.
    private let sharedFeatures = [
        ("photo.on.rectangle.angled", "Custom Cover Art", "A cover generated to match your story, not a stock illustration."),
        ("wand.and.stars", "Your Collaborative Story Partner", "Build continuously on characters, plots, and context."),
        ("book.pages", "Longer Stories", "Remembers your characters and plot, so nothing ever feels like a fresh start.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(sharedFeatures, id: \.1) { symbol, title, detail in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: symbol)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(WPColor.amberDeep)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(title)
                                    .font(.wpSans(13.5, weight: .semibold))
                                    .foregroundStyle(WPColor.ink)
                                Text(detail)
                                    .font(.wpSans(12))
                                    .foregroundStyle(WPColor.inkSoft)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(16)
                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))

                richerStorytellingCard

                VStack(spacing: 14) {
                    ForEach(PlanCatalog.paidPlans) { plan in
                        planCard(plan)
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.error)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SubscriptionFooter()

                #if DEBUG
                if SubscriptionManager.iapDebugPanelEnabled { DebugIAPPanel() }
                if SubscriptionManager.developerTestingEnabled { developerTestingSection }
                #endif
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle("Upgrade")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// "Richer Storytelling" — what Short Stories and Novelettes add
    /// beyond length. Copy comes from `RicherStorytelling` so it matches
    /// the upgrade carousel and the website.
    private var richerStorytellingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(WPColor.amberDeep)
                    Text(RicherStorytelling.heading)
                        .font(.wpSerif(18, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                }
                Text(RicherStorytelling.summary)
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(RicherStorytelling.points) { point in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: point.systemImage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(WPColor.amberDeep)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(point.title)
                            .font(.wpSans(13.5, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Text(point.detail)
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text("Included with Starter, Short Story Writer, and Long Story Writer.")
                .font(.wpSans(11.5, weight: .semibold))
                .foregroundStyle(WPColor.inkFaint)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "crown.fill").foregroundStyle(WPColor.amberDeep)
                Text("Family Road Show Plans")
                    .font(.wpSerif(24, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
            }
            Text("Add cover art to any story, or step up to Short Stories and Long Stories — longer than the Free plan's \(AppConfig.freeTierFragmentCap)-part cap, with richer storytelling.")
                .font(.wpSans(13))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func planCard(_ plan: SubscriptionPlan) -> some View {
        let isOwned = subscriptionManager.activePlanIDs.contains(plan.id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(plan.displayName)
                    .font(.wpSerif(18, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Spacer()
                Text(subscriptionManager.priceLabel(for: plan))
                    .font(.wpSans(13, weight: .bold))
                    .foregroundStyle(WPColor.amberDeep)
            }

            Text(plan.tagline)
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)

            // What this ONE card grants — its story-type allowance (if
            // any), that type's fragment cap, and its own cover-art
            // grant. Every number here stacks with whatever else the
            // reader owns rather than replacing it — see Settings'
            // entitlement card for the combined totals.
            HStack(spacing: 14) {
                Label(plan.entitlementDescription, systemImage: plan.grantsStoryAllowance ? "book.closed" : "photo")
                if let storyType = plan.storyType {
                    Label("Up to \(storyType.fragmentCap) parts per story", systemImage: "text.alignleft")
                }
            }
            .font(.wpSans(11.5, weight: .semibold))
            .foregroundStyle(WPColor.inkFaint)

            if plan.hasCoverArt && plan.grantsStoryAllowance {
                Label("+\(plan.coverArtGranted) cover art generations per \(plan.billingPeriod.noun)", systemImage: "photo")
                    .font(.wpSans(11.5, weight: .semibold))
                    .foregroundStyle(WPColor.inkFaint)
            }

            // Not owned yet: say up front that the allowance has to be used within the subscription period.
            if !isOwned {
                Text("Use them within the subscription \(plan.billingPeriod.noun). Anything unused does not carry over.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Owned: when it ends and what is left of it.
            if isOwned, let usage = subscriptionManager.planUsage(for: plan.id) {
                VStack(alignment: .leading, spacing: 5) {
                    if let expiry = subscriptionManager.expiryLabel(for: plan.id) {
                        Label("Active \(expiry)", systemImage: "calendar")
                    }
                    if let renewal = subscriptionManager.autoRenewLabel(for: plan.id) {
                        Label(renewal, systemImage: "arrow.triangle.2.circlepath")
                    }
                    if usage.storiesGranted > 0, let storyType = plan.storyType {
                        Label("\(storyType.pluralDisplayName) left: \(usage.storiesLeft) of \(usage.storiesGranted)", systemImage: "book.closed")
                    }
                    if usage.coversGranted > 0 {
                        Label("Cover art left: \(usage.coversLeft) of \(usage.coversGranted)", systemImage: "photo")
                    }
                    Text("Use these by the end date above. Anything unused does not carry over.")
                        .font(.wpSans(11.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.wpSans(12, weight: .semibold))
                .foregroundStyle(WPColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(WPColor.amberTint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Button {
                purchase(plan)
            } label: {
                HStack {
                    if purchasingPlanID == plan.id {
                        ProgressView().tint(WPColor.onAccent)
                    } else if isOwned {
                        Image(systemName: "checkmark")
                    }
                    Text(isOwned ? "Owned" : "Add \(plan.displayName)")
                        .font(.wpSans(13.5, weight: .bold))
                }
                .foregroundStyle(WPColor.onAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(isOwned ? WPColor.inkFaint : WPColor.amberDeep, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isOwned || purchasingPlanID != nil)
        }
        .padding(16)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isOwned ? WPColor.amberDeep : WPColor.line, lineWidth: isOwned ? 2 : 1.5)
        )
    }

    private func purchase(_ plan: SubscriptionPlan) {
        errorMessage = nil
        purchasingPlanID = plan.id
        Task {
            do {
                try await subscriptionManager.purchase(plan)
            } catch {
                errorMessage = error.localizedDescription
            }
            purchasingPlanID = nil
        }
    }

    #if DEBUG
    /// Simulator/testing only, never compiled into Release — lets the
    /// whole stacked-entitlement flow (owning several plans at once,
    /// combined counters, gating, this paywall) be exercised with no
    /// Apple Developer account and no `.storekit` configuration needed.
    /// See `SubscriptionManager.debugTogglePlan(_:)`. Free is left out of
    /// the toggle list — it's never purchased or removed, just what's
    /// left when nothing else is owned.
    private var developerTestingSection: some View {
        DebugSubscriptionPanel()
    }
    #endif
}


// MARK: - Sharing the upgrade screen, and the "out of cover art" message

/// `UpgradePlansView` (the screen Settings' "Add or Change Plans" row pushes) shown as a sheet, for the places that
/// are not inside Settings' navigation stack: it gets its own stack and a Done button. One screen, one list of plans.
struct UpgradePlansSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            UpgradePlansView()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

/// The message shown when the reader owns cover art but has used all of it for the period, with a button that opens
/// the upgrade screen. Used by `EndStoryCoverPromptSheet`, `CoverArtOutOfCreditsSheet` and `CoverArtEditorSheet`.
struct CoverArtOutOfCreditsNotice: View {
    static let message = "You've used all the cover art generations included in your plans for this period. Add another plan to get more, or wait for your plans to renew."
    var onUpgrade: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "hourglass").foregroundStyle(WPColor.amberDeep)
                Text("Out of cover art for now")
                    .font(.wpSans(13.5, weight: .bold))
                    .foregroundStyle(WPColor.ink)
            }
            Text(Self.message)
                .font(.wpSans(12))
                .foregroundStyle(WPColor.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onUpgrade) {
                HStack(spacing: 6) {
                    Image(systemName: "crown.fill")
                    Text("See Upgrade Options").fontWeight(.bold)
                }
                .font(.wpSans(13))
                .foregroundStyle(WPColor.amberDeep)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
    }
}

/// Shown when the reader taps the cover art button on a story and has no cover art credit left. Offers the upgrade
/// screen, or the editor for a title-only change (the editor is where the title is edited).
struct CoverArtOutOfCreditsSheet: View {
    var onEditTitleOnly: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showUpgradePlans = false

    var body: some View {
        VStack(spacing: 18) {
            SheetGrabber()
            Image(systemName: "photo.badge.exclamationmark")
                .font(.system(size: 34))
                .foregroundStyle(WPColor.amberDeep)
            Text("You're Out of Cover Art")
                .font(.wpSerifItalic(22, weight: .semibold))
                .foregroundStyle(WPColor.ink)
            Text(CoverArtOutOfCreditsNotice.message)
                .font(.wpSans(13))
                .foregroundStyle(WPColor.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
            VStack(spacing: 10) {
                PrimaryPillButton(title: "See Upgrade Options", systemImage: "crown.fill") { showUpgradePlans = true }
                SecondaryPillButton(title: "Edit Title Only", systemImage: "pencil") { onEditTitleOnly() }
                Button("Not Now") { dismiss() }
                    .font(.wpSans(13, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
            }
            .padding(.horizontal, 24)
            Spacer(minLength: 8)
        }
        .padding(.bottom, 20)
        .background(WPColor.cream.ignoresSafeArea())
        .sheet(isPresented: $showUpgradePlans) {
            UpgradePlansSheet()
                .presentationDetents([.large])
        }
    }
}

/// Shown when the reader owns a plan that covers a story length (Short or Long) but has used every story of it for the
/// period. It is only a message plus a button to the Upgrade Plans screen from Settings: the sales carousel is for
/// readers who own nothing that grants the length. Closes itself if a purchase made from there frees up a story.
struct StoriesOutOfCreditsSheet: View {
    let type: StoryType
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @State private var showUpgradePlans = false

    var body: some View {
        VStack(spacing: 18) {
            SheetGrabber()
            Image(systemName: "hourglass")
                .font(.system(size: 34))
                .foregroundStyle(WPColor.amberDeep)
            Text("You're Out of \(type.pluralDisplayName)")
                .font(.wpSerifItalic(22, weight: .semibold))
                .foregroundStyle(WPColor.ink)
            Text("You've used all the \(type.pluralDisplayName.lowercased()) included in your plans for this period. Add another plan to get more, or wait for your plans to renew.")
                .font(.wpSans(13))
                .foregroundStyle(WPColor.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
            VStack(spacing: 10) {
                PrimaryPillButton(title: "See Upgrade Options", systemImage: "crown.fill") { showUpgradePlans = true }
                Button("Not Now") { dismiss() }
                    .font(.wpSans(13, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
            }
            .padding(.horizontal, 24)
            Spacer(minLength: 8)
        }
        .padding(.bottom, 20)
        .background(WPColor.cream.ignoresSafeArea())
        .sheet(isPresented: $showUpgradePlans) {
            UpgradePlansSheet()
                .presentationDetents([.large])
        }
        .onChange(of: subscriptionManager.remaining(for: type) ?? 0) { _, left in
            if left > 0 { dismiss() }
        }
    }
}

#if DEBUG
/// Developer Testing for the subscription ledger (never compiled into Release). Each "Buy" adds a separate
/// subscription period with its own end date, exactly like a real purchase or renewal, so the "day subscription"
/// check works: set the length to 1 day, buy Starter today, buy Short Story Writer tomorrow, and watch each one drop
/// off the ledger on its own date. The test clock skips ahead without waiting. No StoreKit involved.
struct DebugSubscriptionPanel: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager

    private static let clockSteps: [(label: String, seconds: TimeInterval)] = [
        ("+1 min", 60), ("+1 hour", 3_600), ("+1 day", 86_400), ("+1 year", 31_536_000)
    ]

    private var lengthLabel: String {
        SubscriptionManager.testLengthOptions.first { $0.seconds == subscriptionManager.testGrantSeconds }?.label ?? "custom"
    }

    private func countdown(_ seconds: TimeInterval) -> String {
        if seconds <= 0 { return "expired" }
        let total = Int(seconds)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        let secs = total % 60
        if days > 0 { return "\(days)d \(hours)h left" }
        if hours > 0 { return "\(hours)h \(minutes)m left" }
        return "\(minutes)m \(secs)s left"
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.wpSans(12, weight: .semibold))
            .foregroundStyle(WPColor.ink)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(WPColor.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Developer Testing")
                .font(.wpSans(12, weight: .bold))
                .foregroundStyle(WPColor.inkFaint)
            Text("Each Buy adds a separate subscription period with its own end date, like a real purchase, and plans stack. Choose a short length, buy plans at different times, then watch each one expire on its own. The test clock skips ahead without waiting.")
                .font(.wpSans(11.5))
                .foregroundStyle(WPColor.inkFaint)
                .fixedSize(horizontal: false, vertical: true)

            Menu {
                ForEach(SubscriptionManager.testLengthOptions, id: \.label) { option in
                    Button(option.label) { subscriptionManager.debugSetTestGrantSeconds(option.seconds) }
                }
            } label: {
                HStack {
                    Text("Test subscription length")
                    Spacer()
                    Text(lengthLabel).foregroundStyle(WPColor.inkSoft)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 10))
                }
                .font(.wpSans(12.5, weight: .semibold))
                .foregroundStyle(WPColor.ink)
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(WPColor.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            ForEach(PlanCatalog.paidPlans) { plan in
                let liveCount = subscriptionManager.liveGrants.filter { $0.planID == plan.id }.count
                Button {
                    subscriptionManager.debugGrantPlan(plan.id)
                } label: {
                    HStack {
                        Text("Buy \(plan.displayName)")
                        Spacer()
                        if liveCount > 0 { Text("\(liveCount) active").foregroundStyle(WPColor.inkSoft) }
                    }
                    .font(.wpSans(12.5, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                }
                .buttonStyle(.plain)
                .background(liveCount > 0 ? WPColor.amberTint : WPColor.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Text("Test clock")
                .font(.wpSans(11.5, weight: .bold))
                .foregroundStyle(WPColor.inkFaint)
            HStack(spacing: 6) {
                ForEach(Self.clockSteps, id: \.label) { step in
                    Button { subscriptionManager.debugAdvanceClock(by: step.seconds) } label: { chip(step.label) }
                        .buttonStyle(.plain)
                }
                Button { subscriptionManager.debugResetClock() } label: { chip("Reset") }
                    .buttonStyle(.plain)
            }

            Text("Subscription ledger")
                .font(.wpSans(11.5, weight: .bold))
                .foregroundStyle(WPColor.inkFaint)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(alignment: .leading, spacing: 4) {
                    if subscriptionManager.grants.isEmpty {
                        Text("No paid subscriptions.")
                            .font(.wpSans(11.5))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                    ForEach(subscriptionManager.grants) { grant in
                        let plan = PlanCatalog.plan(for: grant.planID)
                        let left = grant.expiryDate.timeIntervalSince(subscriptionManager.now)
                        Text("\(plan.displayName): \(countdown(left)), ends \(grant.expiryDate.formatted(date: .abbreviated, time: .standard)), stories \(grant.storiesUsed)/\(plan.storiesPerPeriod ?? 0), covers \(grant.coverArtUsed)/\(plan.coverArtGranted)")
                            .font(.wpSans(11.5))
                            .foregroundStyle(left > 0 ? WPColor.ink : WPColor.inkFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Now (test clock): \(subscriptionManager.now.formatted(date: .abbreviated, time: .standard))")
                        .font(.wpSans(11))
                        .foregroundStyle(WPColor.inkFaint)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 6) {
                Button { subscriptionManager.debugResetUsage() } label: { chip("Reset usage") }
                    .buttonStyle(.plain)
                Button { subscriptionManager.debugClearAllGrants() } label: { chip("Remove all plans") }
                    .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
    }
}
#endif

// MARK: - Restore Purchases and subscription terms

/// Shown under the plans on both paywalls (the Settings Upgrade screen and the upgrade sheet). App Review requires a
/// Restore Purchases button for subscriptions, and guideline 3.1.2 requires the renewal terms and links to the Terms
/// of Use and Privacy Policy next to the price. Restoring asks the App Store to sync (it may ask for the Apple ID
/// password) and then rebuilds the ledger from StoreKit; see `SubscriptionManager.restorePurchases()`.
struct SubscriptionFooter: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @State private var isRestoring = false
    @State private var message: String?
    @State private var messageIsError = false

    var body: some View {
        VStack(spacing: 10) {
            Button(action: restore) {
                Text(isRestoring ? "Restoring…" : "Restore Purchases")
                    .font(.wpSans(13, weight: .semibold))
                    .foregroundStyle(WPColor.amberDeep)
            }
            .buttonStyle(.plain)
            .disabled(isRestoring)

            RedeemCodeButton()

            if let message {
                Text(message)
                    .font(.wpSans(12))
                    .foregroundStyle(messageIsError ? WPColor.error : WPColor.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Plans are annual subscriptions. Payment is charged to your Apple ID when you confirm the purchase, and each plan renews automatically every year at the same price unless you cancel at least 24 hours before the end of the period. Manage or cancel in the Settings app on your iPhone: tap your name, then Subscriptions. Stories and covers do not carry over to the next year.")
                .font(.wpSans(11))
                .foregroundStyle(WPColor.inkFaint)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 18) {
                Link("Terms of Use", destination: PrivacyPolicyContent.termsURL)
                Link("Privacy Policy", destination: PrivacyPolicyContent.privacyURL)
                Link("Manage Subscriptions", destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
            }
            .font(.wpSans(11.5, weight: .semibold))
            .foregroundStyle(WPColor.amberDeep)
        }
        .frame(maxWidth: .infinity)
    }

    private func restore() {
        isRestoring = true
        message = nil
        Task {
            do {
                try await subscriptionManager.restorePurchases()
                messageIsError = false
                message = subscriptionManager.activePlanIDs.isEmpty
                    ? "No active purchases were found for this Apple ID."
                    : "Your purchases are up to date."
            } catch {
                messageIsError = true
                message = error.localizedDescription
            }
            isRestoring = false
        }
    }
}

/// "Redeem Code" opens Apple's own sheet for an offer code (see `SubscriptionManager.presentOfferCodeRedemption()`).
/// Used under the plans on both paywalls and in the Settings plan card. Shows nothing but the button unless the sheet
/// cannot be opened.
struct RedeemCodeButton: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 6) {
            Button(action: redeem) {
                Text(isWorking ? "Opening…" : "Redeem Code")
                    .font(.wpSans(13, weight: .semibold))
                    .foregroundStyle(WPColor.amberDeep)
            }
            .buttonStyle(.plain)
            .disabled(isWorking)

            if let errorMessage {
                Text(errorMessage)
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.error)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func redeem() {
        isWorking = true
        errorMessage = nil
        Task {
            do {
                try await subscriptionManager.presentOfferCodeRedemption()
            } catch {
                errorMessage = "The code screen could not be opened. You can also redeem a code in the App Store app: tap your picture, then Redeem Gift Card or Code."
            }
            isWorking = false
        }
    }
}

// MARK: - "Your plan has ended" notice for stories that can no longer be continued

/// The wording for a Short or Long Story whose plan has ended (see `AppState.lockedStoryType(for:)`). Shared by the
/// error thrown from `AppState`, the alert in the Reading Pane, the notice on the library's story sheet and Audio Mode's
/// spoken message, so the reader hears the same thing everywhere.
enum PlanEndedNotice {
    static func message(for type: StoryType?) -> String {
        let name = type?.displayName ?? "story"
        return "You don't have an active \(name) plan, so this story can't be continued or edited. You can still read it and listen to it. Add or renew a plan to keep writing."
    }

    /// Spoken in Audio Mode after the last part has been read.
    static func spoken(for type: StoryType?) -> String {
        let name = type?.displayName ?? "story"
        return "You don't have an active \(name) plan, so this story can't be continued. Open Settings to add or renew a plan."
    }
}

/// A small card shown above the Read / Listen buttons on a story whose plan has ended, with a button to the plans screen.
struct PlanEndedNoticeCard: View {
    var type: StoryType
    var isComplete: Bool
    var onSeePlans: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill").foregroundStyle(WPColor.amberDeep)
                Text("Your \(type.displayName) plan has ended")
                    .font(.wpSans(13.5, weight: .bold))
                    .foregroundStyle(WPColor.ink)
            }
            Text(isComplete
                 ? "You can still read and listen to this story. Extending or editing it needs an active \(type.displayName) plan."
                 : "You can still read and listen to this story, but continuing it needs an active \(type.displayName) plan. Add or renew one to keep writing.")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onSeePlans) {
                Text("See Plans")
                    .font(.wpSans(13, weight: .bold))
                    .foregroundStyle(WPColor.amberDeep)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WPColor.amberTint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}


#if DEBUG
/// In-App Purchase Debug (DEBUG builds only): what the App Store returned for the four products (or which it did
/// not), which App Store environment this build talks to, the active subscriptions StoreKit reports, the ledger, and
/// a running log of every purchase step. Everything is also printed to the Xcode console as "[FamilyRoadShow/IAP]".
struct DebugIAPPanel: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @ObservedObject private var store = IAPDebugStore.shared

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.wpSans(12, weight: .semibold))
            .foregroundStyle(WPColor.ink)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(WPColor.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.wpSans(12, weight: .bold))
            .foregroundStyle(WPColor.ink)
            .padding(.top, 4)
    }

    @ViewBuilder
    private func mono(_ text: String, isError: Bool = false) -> some View {
        if isError {
            Text(text)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(WPColor.error)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        } else {
            Text(text)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    private func lineList(_ rows: [String], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if rows.isEmpty {
                mono(empty)
            } else {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in mono(row) }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("In-App Purchase Debug")
                .font(.wpSans(12, weight: .bold))
                .foregroundStyle(WPColor.inkFaint)
            Text("DEBUG builds only. Shows what the App Store returns and logs every step of a purchase. The same lines go to the Xcode console, prefixed [FamilyRoadShow/IAP].")
                .font(.wpSans(11.5))
                .foregroundStyle(WPColor.inkFaint)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading, spacing: 8) {
                Button { Task { await subscriptionManager.loadProducts() } } label: { chip("Reload products") }
                Button { Task { await subscriptionManager.syncWithStoreKit() } } label: { chip("Sync purchases") }
                Button { Task { await subscriptionManager.debugLogEnvironment() } } label: { chip("Environment") }
                Button { Task { await subscriptionManager.debugDumpAllTransactions() } } label: { chip("All transactions") }
                Button { store.clearLog() } label: { chip("Clear log") }
            }
            .buttonStyle(.plain)

            heading("Environment")
            lineList(store.environment, empty: "Not checked yet. Tap Environment.")

            heading("Products from the App Store")
            mono(store.lastFetch)
            ForEach(store.products) { row in
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .font(.wpSans(12, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    ForEach(Array(row.details.enumerated()), id: \.offset) { _, line in mono(line) }
                }
                .padding(.vertical, 2)
            }
            if !store.missingProductIDs.isEmpty {
                heading("Not returned by the App Store")
                ForEach(store.missingProductIDs, id: \.self) { id in mono(id, isError: true) }
                Text("Usual causes: the subscription's App Store Connect metadata is incomplete (it must show Ready to Submit), the product ID does not match exactly, it was created within the last few hours, the Paid Apps Agreement is not active, or a .storekit file is attached to the Run scheme.")
                    .font(.wpSans(11))
                    .foregroundStyle(WPColor.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }

            heading("Active subscriptions (StoreKit)")
            lineList(store.entitlements, empty: "None reported yet. Tap Sync purchases.")

            heading("Ledger (what the app counts)")
            lineList(subscriptionManager.grants.map { grant in
                "\(grant.planID.rawValue)\(grant.isTest ? " [test]" : "") ends \(grant.expiryDate.formatted(date: .abbreviated, time: .shortened)), stories \(grant.storiesUsed), covers \(grant.coverArtUsed)"
            }, empty: "No grants (Free plan only).")

            if !store.transactionHistory.isEmpty {
                heading("All transactions")
                lineList(store.transactionHistory, empty: "")
            }

            heading("Log (newest first, last 40)")
            lineList(Array(store.lines.suffix(40).reversed()), empty: "Nothing logged yet.")
            ShareLink(item: store.logText) { chip("Share full log") }
        }
        .padding(16)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
    }
}
#endif
