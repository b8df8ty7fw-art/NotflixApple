import SwiftUI
import UIKit
#if os(iOS)
import PhotosUI
#endif

/// Utilitaire de recadrage carré + compression JPEG 256×256 pour stocker une photo de médiathèque légère en Base64.
enum ProfilePhotoHelper {
    static func compressToSquareBase64(_ data: Data, maxDimension: CGFloat = 256, quality: CGFloat = 0.82) -> String? {
        guard let image = UIImage(data: data) else { return nil }
        let origSize = image.size
        guard origSize.width > 0 && origSize.height > 0 else { return nil }
        let side = min(origSize.width, origSize.height)
        let target = min(side, maxDimension)
        let scale = target / side
        let drawWidth = origSize.width * scale
        let drawHeight = origSize.height * scale
        let origin = CGPoint(x: (target - drawWidth) / 2.0, y: (target - drawHeight) / 2.0)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: target, height: target), format: format)
        let square = renderer.image { _ in
            image.draw(in: CGRect(origin: origin, size: CGSize(width: drawWidth, height: drawHeight)))
        }
        guard let jpeg = square.jpegData(compressionQuality: quality) else { return nil }
        return jpeg.base64EncodedString()
    }

    static func decodeBase64Image(_ raw: String?) -> UIImage? {
        guard var str = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !str.isEmpty else { return nil }
        if let comma = str.firstIndex(of: ","), str.hasPrefix("data:") {
            str = String(str[str.index(after: comma)...])
        }
        guard let data = Data(base64Encoded: str, options: .ignoreUnknownCharacters) else { return nil }
        return UIImage(data: data)
    }
}

struct ProfileAvatarView: View {
    let colorHex: String
    var avatarImageBase64: String? = nil
    var avatarImageUrl: String? = nil
    let size: CGFloat
    let isEditing: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.12)
                .fill(Color(hex: colorHex))
                .frame(width: size, height: size)

            if let uiImg = ProfilePhotoHelper.decodeBase64Image(avatarImageBase64) {
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.12))
            } else if let urlStr = avatarImageUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !urlStr.isEmpty {
                CachedAsyncImage(urlString: urlStr) {
                    defaultSmiley
                }
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.12))
            } else {
                defaultSmiley
            }

            if isEditing {
                RoundedRectangle(cornerRadius: size * 0.12)
                    .fill(Color.black.opacity(0.55))
                    .frame(width: size, height: size)
                Image(systemName: "pencil")
                    .font(.system(size: size * 0.28, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
    }

    private var defaultSmiley: some View {
        // Smiley Netflix-style
        VStack(spacing: size * 0.12) {
            HStack(spacing: size * 0.24) {
                Circle().fill(.white.opacity(0.92)).frame(width: size * 0.11, height: size * 0.11)
                Circle().fill(.white.opacity(0.92)).frame(width: size * 0.11, height: size * 0.11)
            }
            SmileArc()
                .stroke(.white.opacity(0.92), style: StrokeStyle(lineWidth: size * 0.06, lineCap: .round))
                .frame(width: size * 0.44, height: size * 0.18)
        }
    }
}

struct SmileArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.maxY)
        )
        return path
    }
}

struct ProfilePickerView: View {
    @EnvironmentObject var appState: AppState
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var hSizeClass
    #endif

    @State private var isManaging = false
    @State private var showEditor = false
    @State private var editingProfile: AddonProfile?
    @State private var draftName = ""
    @State private var draftURL = ""
    @State private var draftTmdbKey = ""
    @State private var draftColor = "#B91C1C"
    @State private var draftAvatarBase64: String? = nil
    @State private var draftAvatarUrl: String = ""
    #if os(iOS)
    @State private var pickedPhotoItem: PhotosPickerItem? = nil
    #endif
    @State private var showNuvioLogin = false
    @State private var nuvioLoginMode = "qr" // "qr" (prioritaire) | "email"
    @State private var nuvioEmailInput = ""
    @State private var nuvioPasswordInput = ""
    #if os(tvOS)
    @FocusState private var focusedProfileId: UUID?
    #endif

    private let palette = ["#B91C1C", "#1D4ED8", "#15803D", "#B45309", "#7E22CE", "#334155"]

    private var useHorizontalLayout: Bool {
        #if os(tvOS)
        return true
        #else
        return hSizeClass == .regular
        #endif
    }

    private var avatarSize: CGFloat {
        #if os(tvOS)
        return 210
        #else
        return useHorizontalLayout ? 150 : 122
        #endif
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.04, green: 0.04, blue: 0.06).ignoresSafeArea()

                VStack(spacing: 28) {
                    HStack {
                        PinceflixBrandView(height: 26)
                        Spacer()
                        #if os(iOS)
                        Button(isManaging ? "Terminé" : "Modifier") {
                            isManaging.toggle()
                        }
                        .foregroundStyle(.white)
                        #endif
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)

                    Spacer()

                    Text(isManaging ? "Gérer les profils" : "Qui est-ce ?")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)

                    if useHorizontalLayout {
                        // iPad & Apple TV : rangée horizontale centrée avec focusSection pour navigation 100 % fluide
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 32) {
                                profileTiles
                            }
                            .padding(.horizontal, 40)
                            .padding(.vertical, 16)
                        }
                        #if os(tvOS)
                        .focusSection()
                        #endif
                    } else {
                        // iPhone : grille 2 colonnes centrée
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.fixed(avatarSize + 12)), GridItem(.fixed(avatarSize + 12))], spacing: 26) {
                                profileTiles
                            }
                            .padding(.vertical, 12)
                        }
                    }

                    HStack(spacing: 20) {
                        Button {
                            isManaging.toggle()
                            #if os(tvOS)
                            if let firstId = appState.profiles.first?.id {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                    focusedProfileId = firstId
                                }
                            }
                            #endif
                        } label: {
                            Text(isManaging ? "Terminé" : "Gérer les profils")
                                .font(.headline.bold())
                        }
                        .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: isManaging, horizontalPadding: 24, verticalPadding: 13))

                        Button {
                            showNuvioLogin = true
                        } label: {
                            Label(
                                appState.nuvioEmail != nil ? "Synchro Nuvio active" : "Connecter compte Nuvio",
                                systemImage: appState.nuvioEmail != nil ? "checkmark.icloud.fill" : "icloud.and.arrow.down"
                            )
                            .font(.headline.bold())
                        }
                        .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: true, accentColor: appState.nuvioEmail != nil ? .green : Color(red: 0.90, green: 0.04, blue: 0.08), horizontalPadding: 24, verticalPadding: 13))
                    }
                    #if os(tvOS)
                    .focusSection()
                    #endif

                    Spacer()
                }
                #if os(tvOS)
                .onAppear {
                    if focusedProfileId == nil, let firstId = appState.profiles.first?.id {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            focusedProfileId = firstId
                        }
                    }
                }
                #endif
            }
            .sheet(isPresented: $showEditor) {
                NavigationStack {
                    Form {
                        Section("Informations du profil") {
                            TextField("Nom du profil (ex. Salon, Famille, Invité...)", text: $draftName)
                            TextField("Lien manifest.json AIOStreams", text: $draftURL)
                                #if os(iOS)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                #endif
                            TextField("Clé API TMDB (optionnel, titres/synopsis FR)", text: $draftTmdbKey)
                                #if os(iOS)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                #endif
                        }

                        Section("Photo & Icône du profil") {
                            HStack(spacing: 16) {
                                ProfileAvatarView(
                                    colorHex: draftColor,
                                    avatarImageBase64: draftAvatarBase64,
                                    avatarImageUrl: draftAvatarUrl.isEmpty ? nil : draftAvatarUrl,
                                    size: 86,
                                    isEditing: false
                                )
                                VStack(alignment: .leading, spacing: 8) {
                                    #if os(iOS)
                                    PhotosPicker(selection: $pickedPhotoItem, matching: .images, photoLibrary: .shared()) {
                                        Label("Choisir dans ma médiathèque", systemImage: "photo.on.rectangle.angled")
                                            .font(.subheadline.bold())
                                    }
                                    #endif
                                    if draftAvatarBase64 != nil || !draftAvatarUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        Button("Supprimer la photo", role: .destructive) {
                                            draftAvatarBase64 = nil
                                            draftAvatarUrl = ""
                                        }
                                        .font(.caption.bold())
                                    } else {
                                        Text("Personnalisez votre profil avec une photo.")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(.vertical, 4)

                            TextField("Ou lien URL d'une photo (optionnel)", text: $draftAvatarUrl)
                                #if os(iOS)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                #endif
                                .onChange(of: draftAvatarUrl) { _, newVal in
                                    if !newVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        draftAvatarBase64 = nil
                                    }
                                }
                        }

                        Section("Couleur d'avatar (si pas de photo)") {
                            HStack(spacing: 12) {
                                ForEach(palette, id: \.self) { hex in
                                    Button {
                                        draftColor = hex
                                    } label: {
                                        Circle()
                                            .fill(Color(hex: hex))
                                            .frame(width: 36, height: 36)
                                            .overlay(
                                                Circle().stroke(.white, lineWidth: draftColor == hex ? 3 : 0)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Section {
                            Button("Enregistrer") {
                                if let existing = editingProfile {
                                    appState.updateProfile(
                                        existing,
                                        name: draftName,
                                        manifestURL: draftURL,
                                        colorHex: draftColor,
                                        tmdbApiKey: draftTmdbKey,
                                        avatarImageBase64: draftAvatarBase64,
                                        avatarImageUrl: draftAvatarUrl,
                                        updateAvatar: true
                                    )
                                    if appState.activeProfileId == existing.id {
                                        Task { await appState.refreshHome() }
                                    }
                                } else {
                                    Task {
                                        await appState.addProfile(
                                            name: draftName,
                                            manifestURL: draftURL,
                                            colorHex: draftColor,
                                            tmdbApiKey: draftTmdbKey,
                                            avatarImageBase64: draftAvatarBase64,
                                            avatarImageUrl: draftAvatarUrl
                                        )
                                    }
                                }
                                showEditor = false
                            }
                            .disabled(draftURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            if let existing = editingProfile {
                                Button("Supprimer ce profil", role: .destructive) {
                                    appState.deleteProfile(existing)
                                    showEditor = false
                                }
                            }
                        }
                    }
                    #if os(iOS)
                    .onChange(of: pickedPhotoItem) { _, newItem in
                        guard let newItem else { return }
                        Task {
                            if let data = try? await newItem.loadTransferable(type: Data.self),
                               let b64 = ProfilePhotoHelper.compressToSquareBase64(data) {
                                await MainActor.run {
                                    draftAvatarBase64 = b64
                                    draftAvatarUrl = ""
                                    pickedPhotoItem = nil
                                }
                            }
                        }
                    }
                    #endif
                    .navigationTitle(editingProfile == nil ? "Ajouter un profil" : "Modifier le profil")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Annuler") { showEditor = false }
                        }
                    }
                }
            }
            .sheet(isPresented: $showNuvioLogin, onDismiss: {
                appState.cancelNuvioQRLogin()
            }) {
                NavigationStack {
                    Form {
                        if let email = appState.nuvioEmail {
                            Section("Compte Nuvio connecté") {
                                Label("Connecté : \(email)", systemImage: "checkmark.icloud.fill")
                                    .foregroundStyle(.green)
                                if !appState.nuvioSyncStatus.isEmpty {
                                    Text(appState.nuvioSyncStatus)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Button("Synchroniser profils & historique maintenant") {
                                    Task {
                                        await appState.syncWithNuvio(pullProfiles: true)
                                        showNuvioLogin = false
                                    }
                                }
                                Button("Déconnecter", role: .destructive) {
                                    appState.signOutNuvio()
                                }
                            }
                        } else {
                            Section("Méthode de connexion Nuvio") {
                                #if os(tvOS)
                                HStack(spacing: 12) {
                                    Button {
                                        nuvioLoginMode = "qr"
                                        if appState.nuvioQRSession == nil { appState.startNuvioQRLogin() }
                                    } label: {
                                        Label("QR Code (Prioritaire)", systemImage: "qrcode")
                                    }
                                    .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: nuvioLoginMode == "qr", horizontalPadding: 16, verticalPadding: 10))

                                    Button {
                                        nuvioLoginMode = "email"
                                        appState.cancelNuvioQRLogin()
                                    } label: {
                                        Label("E-mail & mot de passe", systemImage: "envelope.fill")
                                    }
                                    .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: nuvioLoginMode == "email", horizontalPadding: 16, verticalPadding: 10))
                                }
                                #else
                                Picker("Méthode de connexion", selection: $nuvioLoginMode) {
                                    Text("QR Code (Recommandé)").tag("qr")
                                    Text("E-mail & mot de passe").tag("email")
                                }
                                .pickerStyle(.segmented)
                                .onChange(of: nuvioLoginMode) { _, newMode in
                                    if newMode == "qr" {
                                        if appState.nuvioQRSession == nil { appState.startNuvioQRLogin() }
                                    } else {
                                        appState.cancelNuvioQRLogin()
                                    }
                                }
                                #endif
                            }

                            if nuvioLoginMode == "qr" {
                                Section("Connexion rapide par QR Code (Recommandé)") {
                                    if let qr = appState.nuvioQRSession {
                                        VStack(spacing: 14) {
                                            if let uiImg = NuvioQRCodeGenerator.image(for: qr.verificationURIComplete) {
                                                Image(uiImage: uiImg)
                                                    .interpolation(.none)
                                                    .resizable()
                                                    .scaledToFit()
                                                    .frame(width: 210, height: 210)
                                                    .padding(14)
                                                    .background(Color.white)
                                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                                                    .accessibilityLabel("QR code de connexion Nuvio. Allez sur \(qr.verificationURI) avec le code \(qr.userCode)")
                                            }
                                            Text(qr.userCode)
                                                .font(.system(size: 32, weight: .black, design: .monospaced))
                                                .kerning(4)
                                                .foregroundStyle(.white)
                                            #if !os(tvOS)
                                            if let directUrl = URL(string: qr.verificationURIComplete) {
                                                Link(destination: directUrl) {
                                                    Label("Ouvrir nuvio.tv/link sur cet appareil", systemImage: "safari.fill")
                                                        .font(.subheadline.bold())
                                                        .frame(maxWidth: .infinity)
                                                }
                                                .buttonStyle(.borderedProminent)
                                                .tint(Color(red: 0.90, green: 0.04, blue: 0.08))
                                            }
                                            #endif
                                            Text("Scannez ce QR code ou ouvrez \(qr.verificationURI)")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .multilineTextAlignment(.center)
                                            HStack(spacing: 8) {
                                                ProgressView()
                                                Text("En attente d'autorisation sur le site Nuvio...")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)

                                        Button("Générer un nouveau QR Code") {
                                            appState.startNuvioQRLogin()
                                        }
                                    } else {
                                        if !appState.nuvioQRStatus.isEmpty {
                                            Text(appState.nuvioQRStatus)
                                                .font(.caption)
                                                .foregroundStyle(.orange)
                                        }
                                        Button {
                                            appState.startNuvioQRLogin()
                                        } label: {
                                            Label("Afficher le QR Code Nuvio", systemImage: "qrcode")
                                        }
                                    }
                                    Button {
                                        nuvioLoginMode = "email"
                                        appState.cancelNuvioQRLogin()
                                    } label: {
                                        Label("Préférer e-mail et mot de passe", systemImage: "envelope")
                                    }
                                }
                            } else {
                                Section("Connexion par e-mail et mot de passe Nuvio") {
                                    TextField("Adresse e-mail Nuvio", text: $nuvioEmailInput)
                                        #if os(iOS)
                                        .keyboardType(.emailAddress)
                                        .textContentType(.emailAddress)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        #endif
                                    SecureField("Mot de passe Nuvio", text: $nuvioPasswordInput)
                                        #if os(iOS)
                                        .textContentType(.password)
                                        #endif
                                    if !appState.nuvioSyncStatus.isEmpty {
                                        Text(appState.nuvioSyncStatus)
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                    }
                                    Button(appState.isSyncingNuvio ? "Connexion..." : "Se connecter et importer") {
                                        let e = nuvioEmailInput
                                        let p = nuvioPasswordInput
                                        nuvioPasswordInput = ""
                                        Task {
                                            await appState.signInNuvio(email: e, password: p)
                                            if appState.nuvioEmail != nil {
                                                showNuvioLogin = false
                                            }
                                        }
                                    }
                                    .disabled(appState.isSyncingNuvio || nuvioEmailInput.trimmingCharacters(in: .whitespaces).isEmpty || nuvioPasswordInput.isEmpty)

                                    Button {
                                        nuvioLoginMode = "qr"
                                        appState.startNuvioQRLogin()
                                    } label: {
                                        Label("Revenir au QR Code Nuvio", systemImage: "qrcode")
                                    }
                                }
                            }
                        }
                    }
                    .navigationTitle("Compte Nuvio")
                    .onAppear {
                        if appState.nuvioEmail == nil && nuvioLoginMode == "qr" && appState.nuvioQRSession == nil {
                            appState.startNuvioQRLogin()
                        }
                    }
                    .onChange(of: appState.nuvioEmail) { _, newEmail in
                        if newEmail != nil {
                            showNuvioLogin = false
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Fermer") {
                                appState.cancelNuvioQRLogin()
                                showNuvioLogin = false
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var profileTiles: some View {
        ForEach(appState.profiles) { profile in
            Button {
                if isManaging {
                    editingProfile = profile
                    draftName = profile.name
                    draftURL = profile.manifestURL
                    draftTmdbKey = profile.tmdbApiKey ?? ""
                    draftColor = profile.colorHex ?? "#B91C1C"
                    draftAvatarBase64 = profile.avatarImageBase64
                    draftAvatarUrl = profile.avatarImageUrl ?? ""
                    showEditor = true
                } else {
                    Task { await appState.selectProfile(profile) }
                }
            } label: {
                VStack(spacing: 10) {
                    ZStack(alignment: .topTrailing) {
                        ProfileAvatarView(
                            colorHex: profile.colorHex ?? "#B91C1C",
                            avatarImageBase64: profile.avatarImageBase64,
                            avatarImageUrl: profile.avatarImageUrl,
                            size: avatarSize,
                            isEditing: isManaging
                        )
                        VStack(alignment: .trailing, spacing: 4) {
                            if appState.isProfileTvMode(profile) {
                                Text("TV")
                                    .font(.caption2.weight(.black))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color(red: 0.90, green: 0.04, blue: 0.08))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            if appState.isProfileKidsMode(profile) {
                                Text("ENFANT")
                                    .font(.caption2.weight(.black))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.green)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                        .padding(8)
                    }
                    Text(profile.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            #if os(tvOS)
            .buttonStyle(PinceflixFocusCardButtonStyle(cornerRadius: 20))
            .focused($focusedProfileId, equals: profile.id)
            #else
            .buttonStyle(.plain)
            #endif
            .accessibilityLabel(isManaging ? "Modifier le profil \(profile.name)" : "Ouvrir le profil \(profile.name)")
        }

        // Épuration demandée : Nuvio synchronise tous les profils ; « Source manuelle » n'apparaît qu'en mode Gérer ou si aucun profil n'existe
        if isManaging || appState.profiles.isEmpty {
            Button {
                editingProfile = nil
                draftName = ""
                draftURL = ""
                draftTmdbKey = ""
                draftColor = palette[appState.profiles.count % palette.count]
                draftAvatarBase64 = nil
                draftAvatarUrl = ""
                showEditor = true
            } label: {
                VStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: avatarSize * 0.12)
                        .strokeBorder(Color.gray.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [8]))
                        .frame(width: avatarSize, height: avatarSize)
                        .overlay(
                            Image(systemName: "plus")
                                .font(.system(size: avatarSize * 0.32, weight: .bold))
                                .foregroundStyle(.secondary)
                        )
                    Text("Source manuelle")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            }
            #if os(tvOS)
            .buttonStyle(PinceflixFocusCardButtonStyle(cornerRadius: avatarSize * 0.12))
            #else
            .buttonStyle(.plain)
            #endif
            .accessibilityLabel("Ajouter une source manuelle")
        }
    }
}

extension Color {
    init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
