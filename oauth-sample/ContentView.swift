import SwiftUI

struct ContentView: View {
    @EnvironmentObject var authVM: AuthViewModel

    var body: some View {
        switch authVM.state {
        case .loggedOut:
            LoginView()
        case .loading:
            ProgressView("Signing in…")
        case .loggedIn(let user):
            ProfileView(user: user)
        case .error(let message):
            ErrorView(message: message)
        }
    }
}

// MARK: - Login

struct LoginView: View {
    @EnvironmentObject var authVM: AuthViewModel

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "person.badge.shield.checkmark")
                .font(.system(size: 72))
                .foregroundStyle(.indigo)

            VStack(spacing: 8) {
                Text("Discord OAuth Sample")
                    .font(.title2.bold())
                Text("Sign in with your Discord account to continue.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            Button(action: authVM.signIn) {
                HStack(spacing: 10) {
                    Image(systemName: "gamecontroller.fill")
                    Text("Sign in with Discord")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.indigo)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 40)
        }
    }
}

// MARK: - Profile

struct ProfileView: View {
    @EnvironmentObject var authVM: AuthViewModel
    let user: DiscordUser

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()

                AsyncImage(url: user.avatarURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: "person.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 80))
                }
                .frame(width: 100, height: 100)
                .clipShape(Circle())
                .shadow(radius: 6)

                VStack(spacing: 4) {
                    Text(user.displayName)
                        .font(.title2.bold())
                    Text("@\(user.username)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let email = user.email {
                        Text(email)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer()

                Button(role: .destructive, action: authVM.signOut) {
                    Text("Sign Out")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color(.systemGroupedBackground))
                        .foregroundStyle(.red)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
            }
            .navigationTitle("Profile")
        }
    }
}

// MARK: - Error

struct ErrorView: View {
    @EnvironmentObject var authVM: AuthViewModel
    let message: String

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.red)
            Text("Something went wrong")
                .font(.headline)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("Try Again") {
                authVM.signOut()
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthViewModel())
}
