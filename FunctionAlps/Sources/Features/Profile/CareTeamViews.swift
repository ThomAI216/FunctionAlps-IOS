import SwiftUI

/// A team member's round photo, with the initials on the forest disc while it loads and when it fails (or when there is
/// no photo, as in the showcase). The accessibility label is the name.
struct CareAvatar: View {
    let member: CareMember?
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            initialsDisc
            if let url = CareTeamLogic.photoURL(member?.photoPath) {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        Color.clear
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(FAColor.forestSoft.opacity(0.35), lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(member?.name ?? String(localized: "careTeam.avatar.generic", defaultValue: "Your team"))
    }

    private var initialsDisc: some View {
        ZStack {
            Circle().fill(FAColor.forestGlow)
            if let member, !CareTeamLogic.initials(member.name).isEmpty {
                Text(CareTeamLogic.initials(member.name))
                    .font(FATypography.display(size * 0.4, relativeTo: .title3)).foregroundStyle(FAColor.forest)
            } else {
                Image(systemName: "bubble.left").font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(FAColor.forestSoft)
            }
        }
    }
}

/// Profile's "Your care team", white on the hero's colour: the faces, each name and title, then the pill into Messages.
struct CareTeamCard: View {
    let team: CareTeam
    let onMessage: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                people
                Spacer(minLength: 8)
                message
            }
            VStack(alignment: .leading, spacing: 12) {
                people
                message
            }
        }
        .foregroundStyle(Color.white)
    }

    private var people: some View {
        HStack(spacing: 12) {
            HStack(spacing: -12) {
                ForEach(team.members) { member in
                    CareAvatar(member: member, size: 48)
                        .overlay { Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5) }
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(team.members) { member in
                    Text(line(member)).font(FATypography.sans(16, .medium, relativeTo: .body))
                }
                Text(String(localized: "profile.team", defaultValue: "Your care team"))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.9)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func line(_ member: CareMember) -> String {
        guard let title = CareTeamLogic.title(member, french: CareTeamLogic.appIsFrench), !title.isEmpty else { return member.name }
        return "\(member.name) · \(title)"
    }

    private var message: some View {
        Button(action: onMessage) {
            Text(String(localized: "profile.team.message", defaultValue: "Message your team"))
                .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(Color.white.opacity(0.16), in: Capsule())
                .overlay { Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 1) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The primary pill used by the care-team cards (forest fill, white label).
struct CarePill: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(FATypography.sans(15, .semibold, relativeTo: .headline)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(FAColor.brand, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
