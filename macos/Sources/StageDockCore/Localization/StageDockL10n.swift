import Foundation

// MARK: - Extensible Multi-Language Catalog

public enum AppLanguage: String, Codable, Sendable, Equatable, CaseIterable, Identifiable {
    case system
    case pl
    case en

    public var id: String { rawValue }

    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedLanguage {
        switch self {
        case .pl:
            return .pl
        case .en:
            return .en
        case .system:
            let first = preferredLanguages.first?.lowercased() ?? "en"
            if first.hasPrefix("pl") {
                return .pl
            }
            return .en
        }
    }
}

public enum ResolvedLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case pl
    case en

    public var id: String { rawValue }
}

public enum L10nKey: String, CaseIterable, Sendable {
    // General & Common
    case appName
    case done
    case cancel
    case apply
    case restoreDefault
    case delete
    case edit
    case add
    case refresh
    case clear
    case search
    case close
    case quitStageDock
    case openSettings
    case learnMoreHelp

    // Menu Bar & Context Menu
    case showStageDock
    case hideStageDock
    case restoreNativeDock
    case hideNativeDock
    case stageDockSettingsEllipsis
    case setupWizardEllipsis
    case accessibilityLabel
    case screenRecordingLabel
    case statusGranted
    case statusRequiredClick
    case statusOptionalClick
    case openOrRestore
    case showInFinder
    case previewWindowsEllipsis
    case minimize
    case quitApp
    case forceQuitApp
    case editIconEllipsis
    case pinUnpin
    case addToWorkspace
    case emptyTrash
    case newZone
    case newSpacer
    case removeFromDock

    // Dock Slots & Popovers
    case launchpadApps
    case spotlightSearch
    case shelfTitle
    case clipboardTitle
    case trashTitle
    case trashItemsCount
    case hiddenItems
    case noOpenWindows
    case minimizedLabel
    case previewUnavailable
    case previewMissingSRBanner
    case axMissingBanner
    case grantNow
    case tileLeft
    case tileRight
    case tileMaximize
    case lockPosition
    case softPinTop
    case livePiP
    case addToWorkspaceAction
    case addedToWorkspaceFeedback
    case moveToNextDisplay
    case closeWindow
    case mainDisplayBadge
    case displayNumberBadge
    case folderEmpty
    case folderGrid
    case folderList
    case openInFinder
    case quickLookHint
    case sortByName
    case sortByDate
    case sortByKind
    case filterFilesPlaceholder
    case backFolder
    case shelfEmptyHint
    case sendAllAirDrop
    case removeFromShelf
    case clipboardSearchPlaceholder
    case clipboardEmpty
    case pastePlainText
    case pinItem
    case unpinItem
    case appFolderEmptyHint
    case noActiveModuleView
    case moduleActive

    // Overlays (Switcher, Command Palette, App Grid)
    case windowSwitcherTitle
    case commandPalettePlaceholder
    case appGridTitle
    case appGridSearchPlaceholder
    case appGridAllApps
    case appGridPinToDock
    case appGridOpenApp
    case sectionWorkspaces
    case sectionModules
    case sectionOpenWindows
    case sectionApps
    case sectionDiskFolders
    case sectionShelf
    case sectionClipboard
    case sectionQuickActions
    case keyboardHintNav

    // Settings Sections
    case settingsWindowTitle
    case tabAppearance
    case tabScreenZones
    case tabBehaviorWindows
    case tabWorkspacesShelf
    case tabShortcuts
    case tabModulesSystem
    case settingsSearchPlaceholder
    case settingsNoSearchResults

    // Language & Native Dock Warnings
    case languageSectionTitle
    case languagePickerTitle
    case languageAutoOption
    case languagePolishOption
    case languageEnglishOption
    case languageExtensibleNote
    case nativeDockCollisionTitle
    case nativeDockCollisionBody
    case nativeDockHideAction

    // Appearance Tab
    case livePreviewTitle
    case livePreviewNote
    case themeAndColorsTitle
    case presetLiquidGlass
    case presetLiquidGlassSub
    case presetSolid
    case presetSolidSub
    case presetOled
    case presetOledSub
    case presetMono
    case presetMonoSub
    case presetIslands
    case presetIslandsSub
    case barMaterial
    case barColor
    case monochromeIcons
    case monochromeHoverColor
    case autoContrastText
    case dimensionsAndEffectsTitle
    case iconSize
    case waveMagnification
    case magnificationStrength
    case cornerRadius
    case transparency
    case screenEdgeMargin
    case innerBarPadding
    case overflowBehavior
    case overflowAutoShrink
    case overflowScroll
    case overflowChevron
    case indicatorsTitle
    case indicatorDots
    case indicatorPills
    case indicatorUnderline
    case indicatorWindowsBg
    case indicatorNone
    case activeAppHighlight
    case highlightNone
    case highlightPill
    case highlightBorder
    case highlightGlow
    case highlightLift
    case systemButtonsAndPillsTitle
    case showLaunchpadButton
    case launchpadActionTitle
    case launchpadActionStageDockGrid
    case launchpadActionSystemApps
    case showSpotlightButton
    case spotlightActionTitle
    case spotlightActionPalette
    case spotlightActionSystem
    case systemButtonsPosition
    case posLeft
    case posCenter
    case posRight
    case posHidden
    case wsBorderGlow
    case wsColorDot
    case wsShowLabels
    case wsPillRadius

    // Screen & Zones Tab
    case displaysAndEdgeTitle
    case barDisplayScope
    case allDisplays
    case selectedDisplaysOnly
    case defaultAllDisplays
    case connectedCount
    case primaryBadge
    case defaultEdgeTitle
    case selectedDisplayEdgeTitle
    case edgeTop
    case edgeBottom
    case edgeLeft
    case edgeRight
    case hideNativeMacDock
    case windowGuardTitle
    case autoHideModeTitle
    case autoHideAlwaysVisible
    case autoHideSmartIntellihide
    case autoHideAlwaysHide
    case filterWindowsPerMonitor
    case restoreGlobalDisplaySettings
    case zonesLayoutTitle
    case zonesDragHint
    case addZone
    case addSpacer
    case zoneName
    case zoneIslandBg
    case zoneHidden
    case addAppEllipsis
    case insertElementMenu
    case zoneDiskFolders
    case zoneAppFolders
    case zoneModules
    case zoneRunningApps
    case zoneWorkspaces
    case zoneShelf
    case zoneTrash
    case spacerAfterZone
    case deleteZone
    case zoneEmptyHint
    case iconButton
    case spacerMode
    case spacerFlexible
    case spacerFixed
    case deleteSpacer
    case chooseAppForZone

    // Behavior & Windows Tab
    case iconsAndFoldersBehaviorTitle
    case clickActiveMinimizesHides
    case dimMinimizedApps
    case openFoldersOnHover
    case showAppBadgesTitle
    case protectQuitTitle
    case windowGroupingTitle
    case groupingByApp
    case groupingPerWindow
    case windowMgmtAndAnimationsTitle
    case animateTilingTitle
    case minimizeEffectTitle
    case minimizeScale
    case minimizeGenie
    case defaultLockModeTitle
    case groupFocusTitle

    // Workspaces, Folders & Shelf Tab
    case workspacesSectionTitle
    case workspacesSectionFooter
    case newWorkspaceButton
    case foldersSectionTitle
    case foldersSectionFooter
    case addDiskFolderButton
    case addAppFolderButton
    case shelfAndClipboardTitle
    case shelfAndClipboardFooter
    case enableClipboardMonitor
    case persistClipboardHistoryTitle
    case shakeToSummonShelfTitle
    case clipboardLimit
    case shelfLimit
    case clearShelf
    case clearClipboard

    // Shortcuts Tab
    case shortcutsGlobalTitle
    case shortcutsGlobalFooter
    case shortcutWindowSwitcher
    case shortcutCommandPalette
    case shortcutAppGrid
    case shortcutToggleShelf
    case shortcutToggleNativeDock
    case shortcutToggleStageDock
    case shortcutsBeginnerTipsTitle
    case shortcutsBeginnerTipsBody

    // Modules & System Tab
    case startupAndWizardTitle
    case launchAtLoginTitle
    case initialSetupWizard
    case runSetupWizardEllipsis
    case addonsModulesTitle
    case addonsModulesFooter
    case noInstalledAddons
    case checkingUpdates
    case checkAvailableAddons
    case checkAddonUpdates
    case installAddon
    case updateAddon
    case addonInstalledAndStarted
    case addonInstallError
    case permissionsSectionTitle
    case axPermissionReason
    case srPermissionReason
    case openSystemSettingsButton
    case backupAndMacDockTitle
    case exportJSON
    case importJSON
    case restoreDefaults
    case restoreDefaultsConfirmTitle
    case restoreDefaultsConfirmMessage
    case nativeMacDockTitle
    case nativeMacDockDesc
    case restoreNativeDockButton
    case developerDiagnosticsTitle
    case refreshRegistry
    case copyLogs

    // Onboarding
    case onboardingWindowTitle
    case onboardingWelcomeTitle
    case onboardingStepProgress
    case onboardingStepImport
    case onboardingStepStyle
    case onboardingStepGuide
    case onboardingStepPermissions
    case onboardingStepSummary
    case onboardingBack
    case onboardingNext
    case onboardingSkip
    case onboardingSkipLater
    case onboardingFinishLaunch
    case onboardingStartFromMacTitle
    case onboardingStartFromMacBody
    case onboardingDetectedMacDock
    case onboardingNoPinnedDetected
    case onboardingImportAppsTitle
    case onboardingImportAppsSub
    case onboardingImportGeomTitle
    case onboardingImportGeomSub
    case onboardingEdgeAndStyleTitle
    case onboardingEdgeAndStyleSub
    case onboardingVisualTheme
    case onboardingWindowGuardTitle
    case onboardingWindowGuardSub
    case onboardingHideNativeTitle
    case onboardingHideNativeSub
    case onboardingIntellihideTitle
    case onboardingIntellihideSub
    case onboardingLaunchLoginTitle
    case onboardingLaunchLoginSub
    case onboardingGuideTitle
    case onboardingGuideSub
    case onboardingGuide1Title
    case onboardingGuide1Body
    case onboardingGuide2Title
    case onboardingGuide2Body
    case onboardingGuide3Title
    case onboardingGuide3Body
    case onboardingGuide4Title
    case onboardingGuide4Body
    case onboardingPermsTitle
    case onboardingPermsSub
    case onboardingPermsRefreshNote
    case onboardingSummaryTitle
    case onboardingSummarySub
    case onboardingOpenSettingsAfterTitle
    case onboardingOpenSettingsAfterSub

    // Beginner Help Popover Explanations (?)
    case helpWindowGuard
    case helpAutoHideMode
    case helpLiquidGlassOpacity
    case helpFloatingIslands
    case helpOverflowBehavior
    case helpLaunchpadMode
    case helpSpotlightMode
    case helpWindowGrouping
    case helpLockMode
    case helpGroupFocus
    case helpAppBadges
    case helpProtectQuit
    case helpShakeShelf
    case helpClipboardPersist
    case helpAccessibility
    case helpScreenRecording
    case helpMonochrome
    case helpFilterPerMonitor

    case tabBarEditor
    case tabDisplaysAndBehavior
    case tabWorkspaces
    case tabFoldersAndShelf
    case tabSystemAndAddons

    case subTabStyleColors
    case subTabSizeLayout
    case subTabIndicatorsLabels
    case subTabDisplaysEdge
    case subTabWindowsClicks
    case subTabFoldersBar
    case subTabShelfClipboard
    case subTabGeneralPermissions
    case subTabAddonsModules
    case subTabBackupDiagnostics

    case barPreviewEditHint
    case openInBarEditor
    case inspectorZoneTitle
    case inspectorSpacerTitle
    case inspectorSystemButtonsTitle
    case systemClusterLabel
    case zoneItemGap
    case moveLeft
    case moveRight
    case floatingIslandsActiveBadge

    case showHoverLabelsTitle
    case windowPreviewOnHoverTitle
    case windowPreviewDelayTitle
    case autoHideRevealDelayTitle
    case folderHoverDelayTitle
    case captureScreenshotsTitle
    case emergencyNativeDockFooter
    case shortcutsGesturesTitle
    case gestureOptionQuit
    case gestureDoubleQuit
    case gestureDragFileDrop
    case gestureShakeShelf

    case helpZoneGap
    case helpHoverLabels
    case helpWindowPreviewOnHover
    case helpAutoHideRevealDelay
    case helpFolderHoverDelay
    case helpCaptureScreenshots

    case tabYourBar
    case tabBehaviorAndDisplays
    case tabWorkspaceTools
    case studioSubZones
    case studioSubStyleBlur
    case studioSubDimensions
    case studioSubIndicators
    case blurStrengthTitle
    case helpBlurStrength
    case studioDirectPreviewHint
    case studioEdgeLabel
    case insertHereMenu
    case insertZoneHere
    case insertSpacerHere
    case zoneItemsLabel
    case lockUnlockWindow
}

public enum StageDockL10n {
    private static let externalOverrides: [String: [String: String]] = loadExternalOverrides()

    public static func string(_ key: L10nKey, language: ResolvedLanguage) -> String {
        if let custom = externalOverrides[language.rawValue]?[key.rawValue], !custom.isEmpty {
            return custom
        }
        switch language {
        case .pl:
            return polish[key] ?? english[key] ?? key.rawValue
        case .en:
            return english[key] ?? polish[key] ?? key.rawValue
        }
    }

    public static func format(_ key: L10nKey, language: ResolvedLanguage, _ args: CVarArg...) -> String {
        let pattern = string(key, language: language)
        return String(format: pattern, locale: Locale(identifier: language.rawValue), arguments: args)
    }

    /// Optional external locale JSON files in `~/Library/Application Support/StageDock/locales/<lang>.json`
    /// allow adding or overriding translations without recompiling.
    private static func loadExternalOverrides() -> [String: [String: String]] {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/StageDock/locales", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return [:]
        }
        var result: [String: [String: String]] = [:]
        for file in files where file.pathExtension.lowercased() == "json" {
            let langCode = file.deletingPathExtension().lastPathComponent.lowercased()
            if let data = try? Data(contentsOf: file),
               let dict = try? JSONDecoder().decode([String: String].self, from: data)
            {
                result[langCode] = dict
            }
        }
        return result
    }

    // MARK: - Polish Catalog

    public static let polish: [L10nKey: String] = [
        .appName: "StageDock",
        .done: "Gotowe",
        .cancel: "Anuluj",
        .apply: "Zastosuj",
        .restoreDefault: "Przywróć domyślną",
        .delete: "Usuń",
        .edit: "Edytuj",
        .add: "Dodaj",
        .refresh: "Odśwież",
        .clear: "Wyczyść",
        .search: "Szukaj",
        .close: "Zamknij",
        .quitStageDock: "Zakończ StageDock",
        .openSettings: "Ustawienia StageDock...",
        .learnMoreHelp: "Co to robi?",

        .showStageDock: "Pokaż StageDock",
        .hideStageDock: "Ukryj StageDock",
        .restoreNativeDock: "Przywróć natywny Dock macOS",
        .hideNativeDock: "Ukryj natywny Dock macOS",
        .stageDockSettingsEllipsis: "Ustawienia StageDock...",
        .setupWizardEllipsis: "Kreator konfiguracji...",
        .accessibilityLabel: "Dostępność",
        .screenRecordingLabel: "Nagrywanie ekranu",
        .statusGranted: "Przyznano",
        .statusRequiredClick: "Wymagana (kliknij, aby włączyć)",
        .statusOptionalClick: "Opcjonalne (kliknij, aby włączyć)",
        .openOrRestore: "Otwórz / Przywróć",
        .showInFinder: "Pokaż w Finderze",
        .previewWindowsEllipsis: "Podgląd okien...",
        .minimize: "Minimalizuj",
        .quitApp: "Zakończ",
        .forceQuitApp: "Wymuś zakończenie",
        .editIconEllipsis: "Edytuj ikonę...",
        .pinUnpin: "Przypnij / Odepnij",
        .addToWorkspace: "Dodaj do Wspólnego Widoku",
        .emptyTrash: "Opróżnij Kosz",
        .newZone: "Nowa strefa",
        .newSpacer: "Nowy odstęp",
        .removeFromDock: "Odepnij z paska",

        .launchpadApps: "Aplikacje (Launchpad)",
        .spotlightSearch: "Wyszukiwarka",
        .shelfTitle: "Półka",
        .clipboardTitle: "Schowek",
        .trashTitle: "Kosz",
        .trashItemsCount: "Kosz (%d elem.)",
        .hiddenItems: "Ukryte elementy",
        .noOpenWindows: "Brak otwartych okien",
        .minimizedLabel: "Zminimalizowane",
        .previewUnavailable: "Podgląd niedostępny",
        .previewMissingSRBanner: "Włącz „Nagrywanie ekranu”, aby widzieć miniatury otwartych okien.",
        .axMissingBanner: "Włącz „Dostępność”, aby zamykać, minimalizować i układać okna z paska.",
        .grantNow: "Włącz teraz",
        .tileLeft: "Przypnij do lewej",
        .tileRight: "Przypnij do prawej",
        .tileMaximize: "Maksymalizuj",
        .lockPosition: "Przypnij pozycję",
        .softPinTop: "Zawsze na wierzchu",
        .livePiP: "Podgląd na żywo (PiP)",
        .addToWorkspaceAction: "Dodaj do Wspólnego Widoku",
        .addedToWorkspaceFeedback: "Dodano do widoku „%@”",
        .moveToNextDisplay: "Przenieś na kolejny monitor",
        .closeWindow: "Zamknij okno",
        .mainDisplayBadge: "Główny",
        .displayNumberBadge: "Ekran %d",
        .folderEmpty: "Folder jest pusty",
        .folderGrid: "Siatka",
        .folderList: "Lista",
        .openInFinder: "Otwórz w Finderze",
        .quickLookHint: "Szybki podgląd (Spacja)",
        .sortByName: "Nazwa",
        .sortByDate: "Najnowsze",
        .sortByKind: "Typ",
        .filterFilesPlaceholder: "Filtruj pliki...",
        .backFolder: "Wstecz",
        .shelfEmptyHint: "Upuść pliki tutaj, na ikonę Półki lub potrząśnij plikiem podczas przeciągania",
        .sendAllAirDrop: "Wyślij wszystko przez AirDrop",
        .removeFromShelf: "Usuń z półki",
        .clipboardSearchPlaceholder: "Szukaj w historii schowka...",
        .clipboardEmpty: "Brak wpisów w schowku",
        .pastePlainText: "Kopiuj jako zwykły tekst",
        .pinItem: "Przypnij na stałe",
        .unpinItem: "Odepnij",
        .appFolderEmptyHint: "Przeciągnij aplikację z paska na ikonę folderu, aby ją dodać.",
        .noActiveModuleView: "Brak aktywnego widoku z modułu.",
        .moduleActive: "Aktywny",

        .windowSwitcherTitle: "Przełącznik okien",
        .commandPalettePlaceholder: "Szukaj aplikacji, okien, widoków, folderów i poleceń...",
        .appGridTitle: "Wszystkie aplikacje",
        .appGridSearchPlaceholder: "Szukaj aplikacji po nazwie...",
        .appGridAllApps: "Zainstalowane aplikacje",
        .appGridPinToDock: "Przypnij do paska",
        .appGridOpenApp: "Otwórz",
        .sectionWorkspaces: "Wspólne Widoki",
        .sectionModules: "Moduły",
        .sectionOpenWindows: "Otwarte okna",
        .sectionApps: "Aplikacje",
        .sectionDiskFolders: "Foldery dysku",
        .sectionShelf: "Półka (pliki)",
        .sectionClipboard: "Schowek",
        .sectionQuickActions: "Szybkie akcje StageDock",
        .keyboardHintNav: "↑↓ Nawiguj · Enter Wybierz · Esc Zamknij",

        .settingsWindowTitle: "Ustawienia StageDock",
        .tabAppearance: "Wygląd",
        .tabScreenZones: "Ekran i Strefy",
        .tabBehaviorWindows: "Zachowanie i Okna",
        .tabWorkspacesShelf: "Widoki, Foldery i Półka",
        .tabShortcuts: "Skróty klawiszowe",
        .tabModulesSystem: "System, Język i Dodatki",
        .settingsSearchPlaceholder: "Szukaj ustawienia...",
        .settingsNoSearchResults: "Brak pasujących ustawień w tej karcie.",

        .languageSectionTitle: "Język interfejsu (Language)",
        .languagePickerTitle: "Język aplikacji",
        .languageAutoOption: "Automatyczny (z systemu macOS)",
        .languagePolishOption: "Polski",
        .languageEnglishOption: "English",
        .languageExtensibleNote: "Możesz w każdej chwili zmienić język bez restartu aplikacji.",
        .nativeDockCollisionTitle: "Systemowy Dock macOS jest w tym samym miejscu",
        .nativeDockCollisionBody: "Twój zwykły Dock macOS i StageDock znajdują się na tej samej krawędzi ekranu i mogą się zasłaniać.",
        .nativeDockHideAction: "Ukryj natywny Dock",

        .livePreviewTitle: "Podgląd paska na żywo",
        .livePreviewNote: "Kliknij strefę, aby przejść do jej edycji",
        .themeAndColorsTitle: "Motyw i kolory",
        .presetLiquidGlass: "Płynne szkło",
        .presetLiquidGlassSub: "Przezroczysty",
        .presetSolid: "Jednolity",
        .presetSolidSub: "Klasyczna belka",
        .presetOled: "OLED Czerń",
        .presetOledSub: "Głęboka czerń",
        .presetMono: "Mono",
        .presetMonoSub: "Skala szarości",
        .presetIslands: "Wyspy stref",
        .presetIslandsSub: "Osobne wyspy",
        .barMaterial: "Materiał paska",
        .barColor: "Kolor tła paska",
        .monochromeIcons: "Tryb monochromatyczny ikon",
        .monochromeHoverColor: "Przywróć kolor ikony po najechaniu",
        .autoContrastText: "Automatyczny kontrast tekstu i symboli",
        .dimensionsAndEffectsTitle: "Wymiary i efekty",
        .iconSize: "Rozmiar ikon",
        .waveMagnification: "Powiększenie falowe",
        .magnificationStrength: "Siła powiększenia",
        .cornerRadius: "Zaokrąglenie rogów",
        .transparency: "Przezroczystość",
        .screenEdgeMargin: "Odstęp od krawędzi ekranu",
        .innerBarPadding: "Margines wewnętrzny paska",
        .overflowBehavior: "Gdy zabraknie miejsca na ikony",
        .overflowAutoShrink: "Zmniejsz ikony automatycznie",
        .overflowScroll: "Przewijanie paska",
        .overflowChevron: "Dodatkowe menu »",
        .indicatorsTitle: "Wskaźniki otwartych aplikacji",
        .indicatorDots: "Kropki",
        .indicatorPills: "Pigułki",
        .indicatorUnderline: "Kreska",
        .indicatorWindowsBg: "Tło",
        .indicatorNone: "Brak",
        .activeAppHighlight: "Podświetlenie aktywnej aplikacji",
        .highlightNone: "Brak",
        .highlightPill: "Pigułka",
        .highlightBorder: "Ramka",
        .highlightGlow: "Poświata (Glow)",
        .highlightLift: "Uniesienie (Lift)",
        .systemButtonsAndPillsTitle: "Zachowanie i wygląd pigułek",
        .showLaunchpadButton: "Pokaż przycisk Siatki aplikacji (Launchpad)",
        .launchpadActionTitle: "Akcja przycisku Aplikacje",
        .launchpadActionStageDockGrid: "Siatka aplikacji StageDock (wbudowana)",
        .launchpadActionSystemApps: "Systemowa lista aplikacji macOS",
        .showSpotlightButton: "Pokaż przycisk Wyszukiwarki (Spotlight / Paleta)",
        .spotlightActionTitle: "Akcja przycisku Wyszukiwarki",
        .spotlightActionPalette: "Paleta poleceń StageDock",
        .spotlightActionSystem: "Systemowy Spotlight macOS",
        .systemButtonsPosition: "Położenie przycisków systemowych",
        .posLeft: "Lewo",
        .posCenter: "Środek",
        .posRight: "Prawo",
        .posHidden: "Ukryte",
        .wsBorderGlow: "Ramka i poświata pigułek Widoków",
        .wsColorDot: "Kolorowa kropka Widoku",
        .wsShowLabels: "Nazwy Widoków na pasku poziomym",
        .wsPillRadius: "Zaokrąglenie pigułek Widoków",

        .displaysAndEdgeTitle: "Monitory i krawędź ekranu",
        .barDisplayScope: "Wyświetlanie paska",
        .allDisplays: "Wszystkie monitory",
        .selectedDisplaysOnly: "Tylko wybrane monitory",
        .defaultAllDisplays: "Domyślne (Wszystkie)",
        .connectedCount: "%d podłączone",
        .primaryBadge: "Główny",
        .defaultEdgeTitle: "Krawędź ekranu (Domyślna)",
        .selectedDisplayEdgeTitle: "Krawędź wybranego monitora",
        .edgeTop: "Góra",
        .edgeBottom: "Dół",
        .edgeLeft: "Lewo",
        .edgeRight: "Prawo",
        .hideNativeMacDock: "Ukryj natywny Dock macOS",
        .windowGuardTitle: "Chroń obszar paska przed oknami (WindowGuard)",
        .autoHideModeTitle: "Automatyczne ukrywanie paska",
        .autoHideAlwaysVisible: "Zawsze widoczny",
        .autoHideSmartIntellihide: "Ukryj, gdy okno zasłania (Intellihide)",
        .autoHideAlwaysHide: "Zawsze ukrywaj (wysuń przy krawędzi)",
        .filterWindowsPerMonitor: "Pokazuj otwarte aplikacje tylko z tego monitora",
        .restoreGlobalDisplaySettings: "Przywróć globalne ustawienia dla tego monitora",
        .zonesLayoutTitle: "Strefy i układ elementów na pasku",
        .zonesDragHint: "Przeciągnij strefy powyżej lub ikony na samym pasku, aby zmienić kolejność",
        .addZone: "+ Strefa",
        .addSpacer: "+ Odstęp",
        .zoneName: "Nazwa strefy",
        .zoneIslandBg: "Tło wyspy",
        .zoneHidden: "Ukryta",
        .addAppEllipsis: "+ Dodaj aplikację...",
        .insertElementMenu: "+ Wstaw element",
        .zoneDiskFolders: "Foldery dysku",
        .zoneAppFolders: "Foldery aplikacji",
        .zoneModules: "Zainstalowane dodatki",
        .zoneRunningApps: "Uruchomione aplikacje",
        .zoneWorkspaces: "Wspólne Widoki",
        .zoneShelf: "Półka (Shelf)",
        .zoneTrash: "Kosz",
        .spacerAfterZone: "Odstęp za strefą",
        .deleteZone: "Usuń strefę",
        .zoneEmptyHint: "Strefa jest pusta — kliknij „+ Dodaj aplikację...”, aby przypiąć program.",
        .iconButton: "Ikona...",
        .spacerMode: "Tryb odstępu",
        .spacerFlexible: "Elastyczny",
        .spacerFixed: "Stały",
        .deleteSpacer: "Usuń odstęp",
        .chooseAppForZone: "Wybierz aplikację do strefy",

        .iconsAndFoldersBehaviorTitle: "Zachowanie ikon, powiadomień i folderów",
        .clickActiveMinimizesHides: "Kliknięcie aktywnej aplikacji minimalizuje / ukrywa",
        .dimMinimizedApps: "Przygaś zminimalizowane / ukryte aplikacje",
        .openFoldersOnHover: "Otwieraj foldery na pasku po najechaniu kursorem",
        .showAppBadgesTitle: "Pokazuj czerwone liczniki powiadomień na ikonach aplikacji",
        .protectQuitTitle: "Chroń przed przypadkowym zamknięciem StageDock (podwójne ⌘Q)",
        .windowGroupingTitle: "Grupowanie okien na pasku",
        .groupingByApp: "Według aplikacji",
        .groupingPerWindow: "Osobno dla każdego okna",
        .windowMgmtAndAnimationsTitle: "Zarządzanie oknami i animacje",
        .animateTilingTitle: "Animuj maksymalizację i kafelkowanie okien",
        .minimizeEffectTitle: "Animacja minimalizacji systemowej",
        .minimizeScale: "Skalowanie",
        .minimizeGenie: "Dżin",
        .defaultLockModeTitle: "Domyślny tryb blokady okna",
        .groupFocusTitle: "Group Focus — podnoś wszystkie okna Widoku jednocześnie",

        .workspacesSectionTitle: "Wspólne Widoki",
        .workspacesSectionFooter: "Grupuj ulubione aplikacje i przełączaj całe układy okien jednym kliknięciem.",
        .newWorkspaceButton: "+ Nowy Wspólny Widok",
        .foldersSectionTitle: "Foldery na pasku",
        .foldersSectionFooter: "Szybki dostęp do folderów dysku i grup aplikacji bezpośrednio z paska.",
        .addDiskFolderButton: "+ Dodaj folder dysku...",
        .addAppFolderButton: "+ Dodaj folder aplikacji",
        .shelfAndClipboardTitle: "Półka i Schowek",
        .shelfAndClipboardFooter: "Tymczasowa półka na pliki (przeciągnij i upuść) oraz historia skopiowanych treści.",
        .enableClipboardMonitor: "Włącz monitor schowka w tle",
        .persistClipboardHistoryTitle: "Zapamiętuj historię schowka po restarcie",
        .shakeToSummonShelfTitle: "Potrząśnij kursorem podczas przeciągania pliku, aby wysunąć Półkę",
        .clipboardLimit: "Limit wpisów schowka: %d",
        .shelfLimit: "Limit plików na półce: %d",
        .clearShelf: "Wyczyść półkę",
        .clearClipboard: "Wyczyść historię schowka",

        .shortcutsGlobalTitle: "Globalne skróty klawiszowe",
        .shortcutsGlobalFooter: "Kliknij pole obok funkcji i naciśnij wybraną kombinację klawiszy. Działa w całym systemie.",
        .shortcutWindowSwitcher: "Przełącznik okien (z miniaturami)",
        .shortcutCommandPalette: "Paleta poleceń i wyszukiwarka",
        .shortcutAppGrid: "Siatka wszystkich aplikacji",
        .shortcutToggleShelf: "Otwórz / zamknij Półkę i Schowek",
        .shortcutToggleNativeDock: "Pokaż / ukryj natywny Dock macOS",
        .shortcutToggleStageDock: "Pokaż / ukryj pasek StageDock",
        .shortcutsBeginnerTipsTitle: "Wskazówki dla początkujących",
        .shortcutsBeginnerTipsBody: "• W Przełączniku okien możesz trzymać Option i naciskać Tab, aby przechodzić między oknami — puszczenie klawisza otworzy wybrane okno.\n• W Półce i Folderach naciśnij Spację, aby podejrzeć zaznaczony plik bez otwierania go.",

        .startupAndWizardTitle: "Uruchamianie i kreator",
        .launchAtLoginTitle: "Uruchamiaj StageDock przy logowaniu",
        .initialSetupWizard: "Kreator wstępnej konfiguracji",
        .runSetupWizardEllipsis: "Uruchom kreator konfiguracji...",
        .addonsModulesTitle: "Dodatki (Moduły)",
        .addonsModulesFooter: "Rozszerzaj pasek o lekkie dodatki i widżety statusu.",
        .noInstalledAddons: "Brak zainstalowanych dodatków",
        .checkingUpdates: "Sprawdzanie...",
        .checkAvailableAddons: "Sprawdź dostępne dodatki",
        .checkAddonUpdates: "Sprawdź aktualizacje dodatków",
        .installAddon: "Zainstaluj",
        .updateAddon: "Aktualizuj",
        .addonInstalledAndStarted: "Zainstalowano i uruchomiono dodatek „%@”. Możesz go przypiąć w karcie Ekran i Strefy.",
        .addonInstallError: "Nie udało się zainstalować dodatku: %@",
        .permissionsSectionTitle: "Uprawnienia macOS",
        .axPermissionReason: "Wymagane do ochrony paska przed oknami, zamykania okien, odznak powiadomień oraz układania okien.",
        .srPermissionReason: "Opcjonalne — potrzebne wyłącznie do wyświetlania miniatur otwartych okien i trybu Live PiP.",
        .openSystemSettingsButton: "Otwórz Ustawienia Systemowe",
        .backupAndMacDockTitle: "Kopia zapasowa i Dock macOS",
        .exportJSON: "Eksportuj kopię...",
        .importJSON: "Importuj kopię...",
        .restoreDefaults: "Przywróć domyślne",
        .restoreDefaultsConfirmTitle: "Przywrócić domyślne ustawienia StageDock?",
        .restoreDefaultsConfirmMessage: "Wszystkie własne strefy, kolory i Widoki zostaną zastąpione układem startowym.",
        .nativeMacDockTitle: "Natywny Dock macOS",
        .nativeMacDockDesc: "Przywraca standardowy Dock systemowy, jeśli został ukryty przez StageDock.",
        .restoreNativeDockButton: "Przywróć natywny Dock macOS",
        .developerDiagnosticsTitle: "Dla programistów i diagnostyka",
        .refreshRegistry: "Odśwież",
        .copyLogs: "Kopiuj logi",

        .onboardingWindowTitle: "Konfigurator StageDock",
        .onboardingWelcomeTitle: "Witamy w StageDock",
        .onboardingStepProgress: "Krok %d z %d: %@",
        .onboardingStepImport: "Start i język",
        .onboardingStepStyle: "Wygląd i pozycja",
        .onboardingStepGuide: "Jak używać paska",
        .onboardingStepPermissions: "Uprawnienia",
        .onboardingStepSummary: "Podsumowanie",
        .onboardingBack: "Wstecz",
        .onboardingNext: "Dalej",
        .onboardingSkip: "Pomiń konfigurator",
        .onboardingSkipLater: "Pomiń na później",
        .onboardingFinishLaunch: "Zakończ i uruchom StageDock",
        .onboardingStartFromMacTitle: "Rozpocznij od ustawień swojego Maca",
        .onboardingStartFromMacBody: "StageDock może przenieść Twoje dotychczasowe aplikacje i foldery z dolnego paska macOS, abyś od razu czuł się jak u siebie.",
        .onboardingDetectedMacDock: "Wykryty Dock systemowy macOS",
        .onboardingNoPinnedDetected: "Nie wykryto przypiętych aplikacji w natywnym Docku — zostanie użyty przyjazny układ startowy.",
        .onboardingImportAppsTitle: "Przenieś aplikacje i foldery z paska macOS",
        .onboardingImportAppsSub: "Zachowa obecny zestaw aplikacji i folderów (np. Pobrane) na Twoim pasku StageDock.",
        .onboardingImportGeomTitle: "Dopasuj pozycję i rozmiar ikon",
        .onboardingImportGeomSub: "Przeniesie krawędź ekranu (%@), rozmiar (%d pt) oraz powiększenie ikon.",
        .onboardingEdgeAndStyleTitle: "Krawędź ekranu i wygląd paska",
        .onboardingEdgeAndStyleSub: "Wybierz miejsce paska na ekranie oraz styl dopasowany do Twojego biurka.",
        .onboardingVisualTheme: "Motyw wizualny",
        .onboardingWindowGuardTitle: "Chroń obszar paska przed oknami",
        .onboardingWindowGuardSub: "Maksymalizowane okna automatycznie zostawią miejsce na Twój pasek.",
        .onboardingHideNativeTitle: "Ukryj zwykły Dock macOS",
        .onboardingHideNativeSub: "Wycisza systemowy pasek Apple (zawsze możesz go przywrócić z ikony paska menu lub skrótem z Ustawień).",
        .onboardingIntellihideTitle: "Ukrywaj pasek, gdy okno go zasłania (Intellihide)",
        .onboardingIntellihideSub: "Pasek chowa się tylko wtedy, gdy jakieś okno wejdzie na jego miejsce, i wysuwa się przy krawędzi.",
        .onboardingLaunchLoginTitle: "Uruchamiaj automatycznie po włączeniu Maca",
        .onboardingLaunchLoginSub: "StageDock będzie gotowy do pracy od razu po zalogowaniu.",
        .onboardingGuideTitle: "4 proste gesty na dobry początek",
        .onboardingGuideSub: "Nie musisz znać skrótów — wszystko zrobisz myszką lub gładzikiem:",
        .onboardingGuide1Title: "1. Najedź na ikonę, aby podejrzeć okna",
        .onboardingGuide1Body: "Zobaczysz miniatury otwartych okien i jednym kliknięciem przypniesz je do lewej/prawej połowy ekranu lub zamkniesz.",
        .onboardingGuide2Title: "2. Przeciągaj ikony bezpośrednio na pasku",
        .onboardingGuide2Body: "Chwyć ikonę i przesuń w inne miejsce, albo upuść plik na ikonę aplikacji lub Kosza.",
        .onboardingGuide3Title: "3. Półka tymczasowa i potrząśnięcie",
        .onboardingGuide3Body: "Przeciągasz plik i brakuje Ci miejsca? Potrząśnij kursorem lub upuść go na Półkę — poczeka tam na Ciebie.",
        .onboardingGuide4Title: "4. Wspólne Widoki i szybkie przełączanie",
        .onboardingGuide4Body: "Grupuj aplikacje (np. Praca / Nauka) i otwieraj wszystkie naraz ułożone obok siebie.",
        .onboardingPermsTitle: "Zgody systemowe macOS",
        .onboardingPermsSub: "Aby chronić pasek i pokazywać podglądy okien na żywo, macOS prosi o potwierdzenie poniższych zgód:",
        .onboardingPermsRefreshNote: "Po zaznaczeniu StageDock w Ustawieniach Systemowych status odświeży się tutaj automatycznie w ciągu 1–2 sekund.",
        .onboardingSummaryTitle: "Wszystko gotowe!",
        .onboardingSummarySub: "Sprawdź wybrane ustawienia i uruchom swój nowy pasek StageDock.",
        .onboardingOpenSettingsAfterTitle: "Otwórz pełne Ustawienia StageDock po zakończeniu",
        .onboardingOpenSettingsAfterSub: "Pozwoli od razu ustawić skróty klawiszowe, Widoki i własne ikony.",

        .helpWindowGuard: "Gdy ta opcja jest włączona, maksymalizowane lub powiększane okna zatrzymają się tuż przed paskiem StageDock i nigdy pod niego nie wejdą. Wymaga zgody „Dostępność”.",
        .helpAutoHideMode: "• Zawsze widoczny: pasek nigdy się nie chowa.\n• Gdy okno zasłania (Intellihide): pasek znika tylko wtedy, gdy aktywne lub duże okno zajmuje jego miejsce na ekranie.\n• Zawsze ukrywaj: pasek wysuwa się dopiero po najechaniu kursorem na krawędź ekranu.",
        .helpLiquidGlassOpacity: "Reguluje stopień przyciemnienia i krycia tła paska — pomaga zachować czytelność ikon na bardzo jasnych lub kolorowych tapetach.",
        .helpFloatingIslands: "Włącza osobne, oddzielone pigułki szkła dla każdej strefy zamiast jednej ciągłej belki przez cały pasek.",
        .helpOverflowBehavior: "Określa, co ma się stać, gdy przypniesz bardzo dużo aplikacji na małym ekranie: zmniejszenie ikon, poziome przewijanie albo ukrycie nadmiaru w menu ».",
        .helpLaunchpadMode: "W macOS 26/27 klasyczny Launchpad zastąpiono listą Aplikacje. Tutaj wybierasz, czy przycisk ma otwierać systemową listę macOS, czy wbudowaną Siatkę Aplikacji StageDock.",
        .helpSpotlightMode: "Wybierz, czy kliknięcie lupy ma uruchamiać systemową wyszukiwarkę macOS (Spotlight), czy szybką Paletę Poleceń StageDock (aplikacje, okna, Widoki i historia schowka).",
        .helpWindowGrouping: "„Według aplikacji” grupuje wszystkie okna np. Safari pod jedną ikoną. „Osobno dla każdego okna” działa jak pasek zadań Windows — każde okno ma własny kafelek.",
        .helpLockMode: "• Przypnij pozycję: pilnuje, by okno nie zmieniło rozmiaru ani miejsca.\n• Zawsze u góry: trzyma wybrane okno ponad innymi.\n• Podgląd na żywo (PiP): tworzy pływające mini-okienko podglądu.",
        .helpGroupFocus: "Po kliknięciu Wspólnego Widoku podnosi wszystkie przypisane do niego aplikacje naraz na pierwszy plan.",
        .helpAppBadges: "Odczytuje w tle czerwone kropki i liczniki nieprzeczytanych powiadomień (np. Mail, Wiadomości, Slack). Wymaga zgody „Dostępność”.",
        .helpProtectQuit: "Chroni przed przypadkowym zamknięciem StageDocka skrótem ⌘Q — wymaga szybkiego podwójnego naciśnięcia lub użycia menu.",
        .helpShakeShelf: "Kiedy ciągniesz dowolny plik z Findera lub przeglądarki, szybkie potrząśnięcie myszką otworzy Półkę tuż pod kursorem, byś nie musiał ciągnąć pliku na drugi koniec ekranu.",
        .helpClipboardPersist: "Zapisuje bezpiecznie skopiowane teksty i zdjęcia lokalnie na dysku (automatycznie pomija hasła z menedżerów takich jak 1Password czy Bitwarden).",
        .helpAccessibility: "Uprawnienie systemu macOS potrzebne do wykrywania otwartych okien, układania ich obok siebie (50/50) oraz pilnowania, by nie zasłaniały paska. Wszystkie operacje dzieją się wyłącznie lokalnie.",
        .helpScreenRecording: "Uprawnienie potrzebne wyłącznie do wykonywania lokalnych miniatur okien po najechaniu na ikonę i trybu Live PiP. StageDock niczego nie nagrywa ani nie wysyła.",
        .helpMonochrome: "Wyświetla wszystkie ikony w stonowanej skali szarości, aby nie rozpraszać wzroku. Po najechaniu myszką ikona może odzyskać oryginalne kolory.",
        .helpFilterPerMonitor: "Na drugim monitorze pasek pokaże tylko okna otwarte na tym właśnie ekranie zamiast wszystkich aplikacji z całego Maca.",

        .tabBarEditor: "Edytor paska",
        .tabDisplaysAndBehavior: "Ekrany i okna",
        .tabWorkspaces: "Widoki",
        .tabFoldersAndShelf: "Foldery i półka",
        .tabSystemAndAddons: "System i dodatki",

        .subTabStyleColors: "Styl i kolory",
        .subTabSizeLayout: "Rozmiar i układ",
        .subTabIndicatorsLabels: "Wskaźniki i etykiety",
        .subTabDisplaysEdge: "Monitory i pozycja",
        .subTabWindowsClicks: "Okna i kliknięcia",
        .subTabFoldersBar: "Foldery na pasku",
        .subTabShelfClipboard: "Półka i schowek",
        .subTabGeneralPermissions: "Ogólne i uprawnienia",
        .subTabAddonsModules: "Dodatki (Moduły)",
        .subTabBackupDiagnostics: "Kopia i diagnostyka",

        .barPreviewEditHint: "Kliknij strefę, odstęp lub przyciski systemowe na podglądzie, aby edytować je poniżej bez przełączania zakładek.",
        .openInBarEditor: "Edytuj układ stref…",
        .inspectorZoneTitle: "Edycja wybranej strefy",
        .inspectorSpacerTitle: "Edycja wybranego odstępu",
        .inspectorSystemButtonsTitle: "Przyciski systemowe (Launchpad i Spotlight)",
        .systemClusterLabel: "Systemowe",
        .zoneItemGap: "Odstęp między ikonami",
        .moveLeft: "Przesuń w lewo",
        .moveRight: "Przesuń w prawo",
        .floatingIslandsActiveBadge: "Pływające wyspy aktywne",

        .showHoverLabelsTitle: "Dymki z nazwami ikon po najechaniu",
        .windowPreviewOnHoverTitle: "Podgląd miniatur okien po najechaniu",
        .windowPreviewDelayTitle: "Opóźnienie podglądu okien",
        .autoHideRevealDelayTitle: "Opóźnienie wysunięcia paska",
        .folderHoverDelayTitle: "Opóźnienie otwarcia folderu",
        .captureScreenshotsTitle: "Dodawaj zrzuty ekranu do historii schowka",
        .emergencyNativeDockFooter: "Użyj tego przycisku awaryjnie, jeśli systemowy Dock Apple pozostał ukryty po wyłączeniu lub resecie aplikacji.",
        .shortcutsGesturesTitle: "Przydatne gesty i skróty myszy",
        .gestureOptionQuit: "⌥ + kliknięcie prawym na ikonę → Wymuś zakończenie aplikacji",
        .gestureDoubleQuit: "Dwukrotne ⌘Q (przy włączonej ochronie) → Bezpieczne zamknięcie StageDock",
        .gestureDragFileDrop: "Upuść plik na ikonę aplikacji lub Kosz → Otwórz plikiem lub przenieś do Kosza",
        .gestureShakeShelf: "Potrząśnij przeciąganym plikiem → Natychmiastowa Półka pod kursorem",

        .helpZoneGap: "Określa odstęp pomiędzy sąsiednimi ikonami wewnątrz tylko tej strefy.",
        .helpHoverLabels: "Wyświetla małą etykietę z nazwą aplikacji lub folderu, gdy zatrzymasz kursor nad ikoną.",
        .helpWindowPreviewOnHover: "Po najechaniu na ikonę uruchomionej aplikacji pokazuje miniatury wszystkich jej otwartych okien.",
        .helpAutoHideRevealDelay: "Krótkie opóźnienie przed wysunięciem ukrytego paska zapobiega przypadkowemu otwieraniu go podczas pracy przy krawędzi ekranu.",
        .helpFolderHoverDelay: "Czas (w milisekundach), po którym folder na pasku otworzy się sam po najechaniu kursorem.",
        .helpCaptureScreenshots: "Automatycznie dodaje świeże zrzuty ekranu macOS do historii schowka na Półce.",

        .tabYourBar: "Twój pasek",
        .tabBehaviorAndDisplays: "Zachowanie i ekrany",
        .tabWorkspaceTools: "Przestrzeń robocza",
        .studioSubZones: "Strefy i układ",
        .studioSubStyleBlur: "Styl i blur",
        .studioSubDimensions: "Wymiary",
        .studioSubIndicators: "Wskaźniki",
        .blurStrengthTitle: "Rozmycie tła (Blur)",
        .helpBlurStrength: "Reguluje siłę rozmycia tła pod paskiem (0 = przejrzyste szkło bez rozmycia, 40 = mocne mleczne szkło).",
        .studioDirectPreviewHint: "Kliknij element na pasku, aby go edytować · Przeciągnij strefę, aby zmienić kolejność",
        .studioEdgeLabel: "Krawędź",
        .insertHereMenu: "Wstaw w tym miejscu",
        .insertZoneHere: "Nowa strefa tutaj",
        .insertSpacerHere: "Odstęp tutaj",
        .zoneItemsLabel: "Elementy w strefie",
        .lockUnlockWindow: "Zablokuj / Odblokuj okno"
    ]

    // MARK: - English Catalog

    public static let english: [L10nKey: String] = [
        .appName: "StageDock",
        .done: "Done",
        .cancel: "Cancel",
        .apply: "Apply",
        .restoreDefault: "Restore Default",
        .delete: "Delete",
        .edit: "Edit",
        .add: "Add",
        .refresh: "Refresh",
        .clear: "Clear",
        .search: "Search",
        .close: "Close",
        .quitStageDock: "Quit StageDock",
        .openSettings: "StageDock Settings...",
        .learnMoreHelp: "What does this do?",

        .showStageDock: "Show StageDock",
        .hideStageDock: "Hide StageDock",
        .restoreNativeDock: "Restore Native macOS Dock",
        .hideNativeDock: "Hide Native macOS Dock",
        .stageDockSettingsEllipsis: "StageDock Settings...",
        .setupWizardEllipsis: "Setup Wizard...",
        .accessibilityLabel: "Accessibility",
        .screenRecordingLabel: "Screen Recording",
        .statusGranted: "Granted",
        .statusRequiredClick: "Required (click to enable)",
        .statusOptionalClick: "Optional (click to enable)",
        .openOrRestore: "Open / Restore",
        .showInFinder: "Show in Finder",
        .previewWindowsEllipsis: "Preview Windows...",
        .minimize: "Minimize",
        .quitApp: "Quit",
        .forceQuitApp: "Force Quit",
        .editIconEllipsis: "Edit Icon...",
        .pinUnpin: "Pin / Unpin",
        .addToWorkspace: "Add to Workspace",
        .emptyTrash: "Empty Trash",
        .newZone: "New Zone",
        .newSpacer: "New Spacer",
        .removeFromDock: "Unpin from Dock",

        .launchpadApps: "Applications (Launchpad)",
        .spotlightSearch: "Search",
        .shelfTitle: "Shelf",
        .clipboardTitle: "Clipboard",
        .trashTitle: "Trash",
        .trashItemsCount: "Trash (%d items)",
        .hiddenItems: "Hidden Items",
        .noOpenWindows: "No open windows",
        .minimizedLabel: "Minimized",
        .previewUnavailable: "Preview unavailable",
        .previewMissingSRBanner: "Enable Screen Recording to see live window thumbnails.",
        .axMissingBanner: "Enable Accessibility to close, minimize, and tile windows from the dock.",
        .grantNow: "Enable Now",
        .tileLeft: "Tile Left Half",
        .tileRight: "Tile Right Half",
        .tileMaximize: "Maximize",
        .lockPosition: "Lock Position",
        .softPinTop: "Always on Top",
        .livePiP: "Live PiP",
        .addToWorkspaceAction: "Add to Workspace",
        .addedToWorkspaceFeedback: "Added to “%@”",
        .moveToNextDisplay: "Move to Next Display",
        .closeWindow: "Close Window",
        .mainDisplayBadge: "Main",
        .displayNumberBadge: "Display %d",
        .folderEmpty: "Folder is empty",
        .folderGrid: "Grid",
        .folderList: "List",
        .openInFinder: "Open in Finder",
        .quickLookHint: "Quick Look (Space)",
        .sortByName: "Name",
        .sortByDate: "Newest",
        .sortByKind: "Kind",
        .filterFilesPlaceholder: "Filter files...",
        .backFolder: "Back",
        .shelfEmptyHint: "Drop files here, onto the Shelf icon, or shake while dragging a file",
        .sendAllAirDrop: "Send All via AirDrop",
        .removeFromShelf: "Remove from Shelf",
        .clipboardSearchPlaceholder: "Search clipboard history...",
        .clipboardEmpty: "No clipboard entries",
        .pastePlainText: "Copy as Plain Text",
        .pinItem: "Pin",
        .unpinItem: "Unpin",
        .appFolderEmptyHint: "Drag an app from the dock onto this folder icon to add it.",
        .noActiveModuleView: "No active view from module.",
        .moduleActive: "Active",

        .windowSwitcherTitle: "Window Switcher",
        .commandPalettePlaceholder: "Search apps, windows, workspaces, folders, and commands...",
        .appGridTitle: "All Applications",
        .appGridSearchPlaceholder: "Search applications...",
        .appGridAllApps: "Installed Applications",
        .appGridPinToDock: "Pin to Dock",
        .appGridOpenApp: "Open",
        .sectionWorkspaces: "Workspaces",
        .sectionModules: "Add-ons",
        .sectionOpenWindows: "Open Windows",
        .sectionApps: "Applications",
        .sectionDiskFolders: "Disk Folders",
        .sectionShelf: "Shelf (Files)",
        .sectionClipboard: "Clipboard",
        .sectionQuickActions: "StageDock Actions",
        .keyboardHintNav: "↑↓ Navigate · Enter Select · Esc Close",

        .settingsWindowTitle: "StageDock Settings",
        .tabAppearance: "Appearance",
        .tabScreenZones: "Displays & Zones",
        .tabBehaviorWindows: "Behavior & Windows",
        .tabWorkspacesShelf: "Workspaces, Folders & Shelf",
        .tabShortcuts: "Keyboard Shortcuts",
        .tabModulesSystem: "System, Language & Add-ons",
        .settingsSearchPlaceholder: "Search settings...",
        .settingsNoSearchResults: "No matching settings in this section.",

        .languageSectionTitle: "Interface Language",
        .languagePickerTitle: "App Language",
        .languageAutoOption: "Automatic (macOS System)",
        .languagePolishOption: "Polski",
        .languageEnglishOption: "English",
        .languageExtensibleNote: "Language changes apply immediately across the entire app without restarting.",
        .nativeDockCollisionTitle: "Native macOS Dock is on the same edge",
        .nativeDockCollisionBody: "Apple's built-in Dock and StageDock are anchored to the same screen edge and may overlap.",
        .nativeDockHideAction: "Hide Native Dock",

        .livePreviewTitle: "Live Dock Preview",
        .livePreviewNote: "Click a zone to edit it",
        .themeAndColorsTitle: "Theme & Colors",
        .presetLiquidGlass: "Liquid Glass",
        .presetLiquidGlassSub: "Translucent",
        .presetSolid: "Solid",
        .presetSolidSub: "Classic bar",
        .presetOled: "OLED Black",
        .presetOledSub: "Deep black",
        .presetMono: "Mono",
        .presetMonoSub: "Grayscale",
        .presetIslands: "Islands",
        .presetIslandsSub: "Floating zones",
        .barMaterial: "Bar Material",
        .barColor: "Bar Background Color",
        .monochromeIcons: "Monochrome Icons",
        .monochromeHoverColor: "Restore Icon Color on Hover",
        .autoContrastText: "Auto-Contrast Text & Symbols",
        .dimensionsAndEffectsTitle: "Dimensions & Effects",
        .iconSize: "Icon Size",
        .waveMagnification: "Wave Magnification",
        .magnificationStrength: "Magnification Strength",
        .cornerRadius: "Corner Radius",
        .transparency: "Opacity / Transparency",
        .screenEdgeMargin: "Screen Edge Margin",
        .innerBarPadding: "Inner Bar Padding",
        .overflowBehavior: "When Icons Overflow",
        .overflowAutoShrink: "Auto-Shrink Icons",
        .overflowScroll: "Scroll Bar",
        .overflowChevron: "Overflow Menu »",
        .indicatorsTitle: "Running App Indicators",
        .indicatorDots: "Dots",
        .indicatorPills: "Pills",
        .indicatorUnderline: "Underline",
        .indicatorWindowsBg: "Tint",
        .indicatorNone: "None",
        .activeAppHighlight: "Active App Highlight",
        .highlightNone: "None",
        .highlightPill: "Pill",
        .highlightBorder: "Border",
        .highlightGlow: "Glow",
        .highlightLift: "Lift",
        .systemButtonsAndPillsTitle: "Workspace Pill Appearance & Behavior",
        .showLaunchpadButton: "Show Applications Button (Launchpad)",
        .launchpadActionTitle: "Applications Button Action",
        .launchpadActionStageDockGrid: "StageDock App Grid (Built-in)",
        .launchpadActionSystemApps: "macOS System Applications View",
        .showSpotlightButton: "Show Search Button (Spotlight / Palette)",
        .spotlightActionTitle: "Search Button Action",
        .spotlightActionPalette: "StageDock Command Palette",
        .spotlightActionSystem: "macOS System Spotlight",
        .systemButtonsPosition: "System Buttons Placement",
        .posLeft: "Left",
        .posCenter: "Center",
        .posRight: "Right",
        .posHidden: "Hidden",
        .wsBorderGlow: "Workspace Pill Border & Glow",
        .wsColorDot: "Workspace Color Dot",
        .wsShowLabels: "Show Workspace Names on Horizontal Bar",
        .wsPillRadius: "Workspace Pill Corner Radius",

        .displaysAndEdgeTitle: "Displays & Screen Edge",
        .barDisplayScope: "Show Dock On",
        .allDisplays: "All Displays",
        .selectedDisplaysOnly: "Selected Displays Only",
        .defaultAllDisplays: "Default (All)",
        .connectedCount: "%d connected",
        .primaryBadge: "Primary",
        .defaultEdgeTitle: "Screen Edge (Default)",
        .selectedDisplayEdgeTitle: "Selected Display Edge",
        .edgeTop: "Top",
        .edgeBottom: "Bottom",
        .edgeLeft: "Left",
        .edgeRight: "Right",
        .hideNativeMacDock: "Hide Native macOS Dock",
        .windowGuardTitle: "Protect Dock Area from Windows (WindowGuard)",
        .autoHideModeTitle: "Auto-Hide Behavior",
        .autoHideAlwaysVisible: "Always Visible",
        .autoHideSmartIntellihide: "Hide When Window Overlaps (Intellihide)",
        .autoHideAlwaysHide: "Always Auto-Hide (Reveal on Edge)",
        .filterWindowsPerMonitor: "Show Running Apps Only from This Display",
        .restoreGlobalDisplaySettings: "Reset Display to Global Defaults",
        .zonesLayoutTitle: "Dock Zones & Item Layout",
        .zonesDragHint: "Drag zones above or icons directly on the dock to reorder",
        .addZone: "+ Zone",
        .addSpacer: "+ Spacer",
        .zoneName: "Zone Name",
        .zoneIslandBg: "Island Background",
        .zoneHidden: "Hidden",
        .addAppEllipsis: "+ Add App...",
        .insertElementMenu: "+ Insert Item",
        .zoneDiskFolders: "Disk Folders",
        .zoneAppFolders: "App Folders",
        .zoneModules: "Installed Add-ons",
        .zoneRunningApps: "Running Apps",
        .zoneWorkspaces: "Workspaces",
        .zoneShelf: "Shelf",
        .zoneTrash: "Trash",
        .spacerAfterZone: "Spacer After Zone",
        .deleteZone: "Delete Zone",
        .zoneEmptyHint: "This zone is empty — click “+ Add App...” to pin an application.",
        .iconButton: "Icon...",
        .spacerMode: "Spacer Mode",
        .spacerFlexible: "Flexible",
        .spacerFixed: "Fixed",
        .deleteSpacer: "Delete Spacer",
        .chooseAppForZone: "Choose Application for Zone",

        .iconsAndFoldersBehaviorTitle: "Icons, Badges & Folders",
        .clickActiveMinimizesHides: "Click Active App to Minimize / Hide",
        .dimMinimizedApps: "Dim Minimized / Hidden Apps",
        .openFoldersOnHover: "Open Dock Folders on Hover",
        .showAppBadgesTitle: "Show Unread Notification Badges on App Icons",
        .protectQuitTitle: "Protect StageDock from Accidental Quit (Double ⌘Q)",
        .windowGroupingTitle: "Window Grouping on Dock",
        .groupingByApp: "By Application",
        .groupingPerWindow: "Per Window (Taskbar Style)",
        .windowMgmtAndAnimationsTitle: "Window Management & Animations",
        .animateTilingTitle: "Animate Window Maximize & Tiling",
        .minimizeEffectTitle: "System Minimize Effect",
        .minimizeScale: "Scale",
        .minimizeGenie: "Genie",
        .defaultLockModeTitle: "Default Window Lock Mode",
        .groupFocusTitle: "Group Focus — Raise All Workspace Windows Together",

        .workspacesSectionTitle: "Workspaces",
        .workspacesSectionFooter: "Group your favorite apps and switch entire window layouts with one click.",
        .newWorkspaceButton: "+ New Workspace",
        .foldersSectionTitle: "Dock Folders",
        .foldersSectionFooter: "Quick access to disk folders and app groups directly from the dock.",
        .addDiskFolderButton: "+ Add Disk Folder...",
        .addAppFolderButton: "+ Add App Folder",
        .shelfAndClipboardTitle: "Shelf & Clipboard",
        .shelfAndClipboardFooter: "Temporary drag-and-drop file shelf and copied history.",
        .enableClipboardMonitor: "Enable Background Clipboard Monitor",
        .persistClipboardHistoryTitle: "Remember Clipboard History Across Restarts",
        .shakeToSummonShelfTitle: "Shake Cursor While Dragging a File to Summon Shelf",
        .clipboardLimit: "Clipboard History Limit: %d",
        .shelfLimit: "Shelf File Limit: %d",
        .clearShelf: "Clear Shelf",
        .clearClipboard: "Clear Clipboard History",

        .shortcutsGlobalTitle: "Global Keyboard Shortcuts",
        .shortcutsGlobalFooter: "Click any field to record a custom shortcut. Works anywhere in macOS.",
        .shortcutWindowSwitcher: "Window Switcher (with Thumbnails)",
        .shortcutCommandPalette: "Command Palette & Search",
        .shortcutAppGrid: "All Applications Grid",
        .shortcutToggleShelf: "Open / Close Shelf & Clipboard",
        .shortcutToggleNativeDock: "Show / Hide Native macOS Dock",
        .shortcutToggleStageDock: "Show / Hide StageDock Bar",
        .shortcutsBeginnerTipsTitle: "Tips for Beginners",
        .shortcutsBeginnerTipsBody: "• In the Window Switcher, hold Option and press Tab to cycle windows — releasing Option switches immediately.\n• In the Shelf and Disk Folders, press Spacebar to preview any selected file with Quick Look.",

        .startupAndWizardTitle: "Startup & Setup Wizard",
        .launchAtLoginTitle: "Launch StageDock at Login",
        .initialSetupWizard: "Initial Setup Wizard",
        .runSetupWizardEllipsis: "Run Setup Wizard...",
        .addonsModulesTitle: "Add-ons (Modules)",
        .addonsModulesFooter: "Extend the dock with lightweight add-ons and status widgets.",
        .noInstalledAddons: "No add-ons installed",
        .checkingUpdates: "Checking...",
        .checkAvailableAddons: "Check Available Add-ons",
        .checkAddonUpdates: "Check Add-on Updates",
        .installAddon: "Install",
        .updateAddon: "Update",
        .addonInstalledAndStarted: "Installed and started “%@”. You can place it on the bar in Displays & Zones.",
        .addonInstallError: "Failed to install add-on: %@",
        .permissionsSectionTitle: "macOS Permissions",
        .axPermissionReason: "Required to keep windows clear of the dock, close/tile windows, and show unread badges.",
        .srPermissionReason: "Optional — only used locally for live window hover previews and Live PiP.",
        .openSystemSettingsButton: "Open System Settings",
        .backupAndMacDockTitle: "Backup & macOS Dock",
        .exportJSON: "Export Backup...",
        .importJSON: "Import Backup...",
        .restoreDefaults: "Reset to Defaults",
        .restoreDefaultsConfirmTitle: "Reset StageDock to Default Settings?",
        .restoreDefaultsConfirmMessage: "All custom zones, themes, and workspaces will be replaced with defaults.",
        .nativeMacDockTitle: "Native macOS Dock",
        .nativeMacDockDesc: "Restores Apple's built-in Dock if it was hidden by StageDock.",
        .restoreNativeDockButton: "Restore Native macOS Dock",
        .developerDiagnosticsTitle: "Developer & Diagnostics",
        .refreshRegistry: "Refresh",
        .copyLogs: "Copy Logs",

        .onboardingWindowTitle: "StageDock Setup",
        .onboardingWelcomeTitle: "Welcome to StageDock",
        .onboardingStepProgress: "Step %d of %d: %@",
        .onboardingStepImport: "Start & Language",
        .onboardingStepStyle: "Style & Position",
        .onboardingStepGuide: "How to Use",
        .onboardingStepPermissions: "Permissions",
        .onboardingStepSummary: "Summary",
        .onboardingBack: "Back",
        .onboardingNext: "Next",
        .onboardingSkip: "Skip Setup",
        .onboardingSkipLater: "Skip for Now",
        .onboardingFinishLaunch: "Finish & Launch StageDock",
        .onboardingStartFromMacTitle: "Start with Your Mac's Setup",
        .onboardingStartFromMacBody: "StageDock can import your pinned apps and folders from Apple's built-in Dock so you feel right at home immediately.",
        .onboardingDetectedMacDock: "Detected macOS Dock",
        .onboardingNoPinnedDetected: "No pinned apps found in the native Dock — a friendly starter layout will be used.",
        .onboardingImportAppsTitle: "Import pinned apps and folders from macOS Dock",
        .onboardingImportAppsSub: "Keeps your current apps and folders (such as Downloads) on your StageDock bar.",
        .onboardingImportGeomTitle: "Match edge position and icon size",
        .onboardingImportGeomSub: "Copies your screen edge (%@), icon size (%d pt), and magnification.",
        .onboardingEdgeAndStyleTitle: "Screen Edge & Bar Theme",
        .onboardingEdgeAndStyleSub: "Choose where the dock sits on your main display and pick a visual style.",
        .onboardingVisualTheme: "Visual Theme",
        .onboardingWindowGuardTitle: "Keep windows clear of the dock",
        .onboardingWindowGuardSub: "Maximized windows automatically leave space for your dock bar.",
        .onboardingHideNativeTitle: "Hide the built-in macOS Dock",
        .onboardingHideNativeSub: "Tucks away Apple's Dock (you can restore it anytime from the menu bar or Settings shortcut).",
        .onboardingIntellihideTitle: "Auto-hide when windows overlap (Intellihide)",
        .onboardingIntellihideSub: "Hides only when an open window overlaps the dock area, and reveals at the edge.",
        .onboardingLaunchLoginTitle: "Start automatically when you log in",
        .onboardingLaunchLoginSub: "StageDock launches automatically whenever your Mac starts.",
        .onboardingGuideTitle: "4 Easy Gestures to Get Started",
        .onboardingGuideSub: "No shortcuts required — everything works intuitively with your mouse or trackpad:",
        .onboardingGuide1Title: "1. Hover an icon to preview open windows",
        .onboardingGuide1Body: "See live thumbnails of open windows and snap them left/right or close them in one click.",
        .onboardingGuide2Title: "2. Drag icons directly on the dock",
        .onboardingGuide2Body: "Reorder pinned apps right on the bar, or drop files onto an app or Trash icon.",
        .onboardingGuide3Title: "3. Temporary Shelf & Shake-to-Summon",
        .onboardingGuide3Body: "Dragging a file and need a pause? Shake your cursor or drop it on the Shelf — it waits right there.",
        .onboardingGuide4Title: "4. Workspaces & Quick Switching",
        .onboardingGuide4Body: "Group apps for Work or Study and open them all tiled side-by-side in one click.",
        .onboardingPermsTitle: "macOS Privacy Permissions",
        .onboardingPermsSub: "To protect the dock area and show live window previews, macOS asks you to approve these permissions:",
        .onboardingPermsRefreshNote: "Once enabled in System Settings, the status above updates automatically within 1–2 seconds.",
        .onboardingSummaryTitle: "Everything is Ready!",
        .onboardingSummarySub: "Review your selections and launch your new StageDock bar.",
        .onboardingOpenSettingsAfterTitle: "Open full StageDock Settings after setup",
        .onboardingOpenSettingsAfterSub: "Customize keyboard shortcuts, workspaces, and custom icons right away.",

        .helpWindowGuard: "When enabled, maximized or zoomed windows stop cleanly before StageDock instead of going underneath it. Requires Accessibility permission.",
        .helpAutoHideMode: "• Always Visible: the bar stays on screen.\n• Hide When Window Overlaps (Intellihide): hides only when a window touches the dock area.\n• Always Auto-Hide: reveals smoothly when your pointer reaches the screen edge.",
        .helpLiquidGlassOpacity: "Adjusts background tinting and opacity so dock icons remain legible over bright or busy wallpapers.",
        .helpFloatingIslands: "Displays each dock zone as its own separate glass island instead of one continuous bar.",
        .helpOverflowBehavior: "Controls what happens when too many icons are pinned on a small display: auto-shrink icons, scroll horizontally, or tuck extras into a » menu.",
        .helpLaunchpadMode: "macOS 26+ replaced the classic Launchpad with Applications. Choose whether this button opens macOS Applications or StageDock's built-in App Grid.",
        .helpSpotlightMode: "Choose whether the search button opens macOS Spotlight or StageDock's fast Command Palette (apps, windows, workspaces, and clipboard).",
        .helpWindowGrouping: "“By Application” groups all windows (e.g. Safari) under one icon. “Per Window” gives each open window its own dock tile like a taskbar.",
        .helpLockMode: "• Lock Position: prevents a window from moving or resizing.\n• Always on Top: keeps the window above others.\n• Live PiP: opens a floating live mini-preview panel.",
        .helpGroupFocus: "Clicking a Workspace brings all of its assigned apps forward together.",
        .helpAppBadges: "Reads red unread notification badges (e.g. Mail, Messages, Slack) in the background. Requires Accessibility permission.",
        .helpProtectQuit: "Prevents closing StageDock with a single accidental ⌘Q by requiring a quick double-press.",
        .helpShakeShelf: "While dragging any file in Finder or a browser, shaking the pointer back and forth pops up the Shelf right under your cursor.",
        .helpClipboardPersist: "Saves copied text and images locally so they survive restarts (automatically skips passwords from 1Password, Bitwarden, etc.).",
        .helpAccessibility: "Required by macOS to detect open windows, tile them side-by-side, and keep windows clear of the dock. Everything runs locally on your Mac.",
        .helpScreenRecording: "Used strictly locally to capture window thumbnails on hover and Live PiP. StageDock never records or uploads your screen.",
        .helpMonochrome: "Renders dock icons in clean grayscale to reduce visual clutter, optionally restoring full color when you hover over an icon.",
        .helpFilterPerMonitor: "Each display's dock bar shows only apps with windows on that specific screen.",

        .tabBarEditor: "Bar Editor",
        .tabDisplaysAndBehavior: "Displays & Windows",
        .tabWorkspaces: "Workspaces",
        .tabFoldersAndShelf: "Folders & Shelf",
        .tabSystemAndAddons: "System & Add-ons",

        .subTabStyleColors: "Style & Colors",
        .subTabSizeLayout: "Size & Layout",
        .subTabIndicatorsLabels: "Indicators & Labels",
        .subTabDisplaysEdge: "Displays & Edge",
        .subTabWindowsClicks: "Windows & Clicks",
        .subTabFoldersBar: "Dock Folders",
        .subTabShelfClipboard: "Shelf & Clipboard",
        .subTabGeneralPermissions: "General & Permissions",
        .subTabAddonsModules: "Add-ons",
        .subTabBackupDiagnostics: "Backup & Diagnostics",

        .barPreviewEditHint: "Click any zone, spacer, or system cluster in the preview to edit it directly below.",
        .openInBarEditor: "Edit Zones & Items…",
        .inspectorZoneTitle: "Selected Zone",
        .inspectorSpacerTitle: "Selected Spacer",
        .inspectorSystemButtonsTitle: "System Buttons (Launchpad & Spotlight)",
        .systemClusterLabel: "System",
        .zoneItemGap: "Spacing Between Icons",
        .moveLeft: "Move Left",
        .moveRight: "Move Right",
        .floatingIslandsActiveBadge: "Floating Islands Active",

        .showHoverLabelsTitle: "Show Icon Labels on Hover",
        .windowPreviewOnHoverTitle: "Show Window Thumbnails on Hover",
        .windowPreviewDelayTitle: "Window Preview Delay",
        .autoHideRevealDelayTitle: "Auto-Hide Reveal Delay",
        .folderHoverDelayTitle: "Folder Hover Open Delay",
        .captureScreenshotsTitle: "Save New Screenshots to Clipboard History",
        .emergencyNativeDockFooter: "Use this as a fallback if Apple's built-in Dock stayed hidden after quitting or resetting.",
        .shortcutsGesturesTitle: "Useful Mouse & Modifier Actions",
        .gestureOptionQuit: "⌥ + Right-click app icon → Force Quit application",
        .gestureDoubleQuit: "Double ⌘Q (when protected) → Safely quit StageDock",
        .gestureDragFileDrop: "Drop file on App or Trash → Open with app or move to Trash",
        .gestureShakeShelf: "Shake dragged file → Pop up Shelf right under cursor",

        .helpZoneGap: "Controls spacing between neighboring icons inside this zone.",
        .helpHoverLabels: "Displays a crisp floating label with the app or folder name when your pointer pauses over an icon.",
        .helpWindowPreviewOnHover: "Hovering over a running app reveals thumbnails of its open windows for quick switching or closing.",
        .helpAutoHideRevealDelay: "Adds a brief delay before revealing a hidden bar so brushing the screen edge by accident won't trigger it.",
        .helpFolderHoverDelay: "Delay in milliseconds your pointer must rest over a dock folder before it opens automatically.",
        .helpCaptureScreenshots: "Automatically saves new macOS screenshots into your Shelf clipboard history.",

        .tabYourBar: "Your Bar",
        .tabBehaviorAndDisplays: "Behavior & Displays",
        .tabWorkspaceTools: "Workspace Tools",
        .studioSubZones: "Zones & Layout",
        .studioSubStyleBlur: "Style & Blur",
        .studioSubDimensions: "Dimensions",
        .studioSubIndicators: "Indicators",
        .blurStrengthTitle: "Background Blur",
        .helpBlurStrength: "Controls how strongly desktop content behind the bar is blurred (0 = crystal clear glass, 40 = deep frosted glass).",
        .studioDirectPreviewHint: "Click any block on the bar to edit · Drag zones or spacers directly to reorder",
        .studioEdgeLabel: "Edge",
        .insertHereMenu: "Insert Here",
        .insertZoneHere: "New Zone Here",
        .insertSpacerHere: "Spacer Here",
        .zoneItemsLabel: "Zone Items",
        .lockUnlockWindow: "Lock / Unlock Window"
    ]
}
