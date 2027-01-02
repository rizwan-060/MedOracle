import 'package:material_ui/material_ui.dart';

/// Central color palette for MedOracle adhering strictly to @AGENTS.md.
///
/// Widget files must never hardcode hex values - every color used anywhere in
/// the app is declared here as a named token.
abstract final class AppColors {
  //
  // ---------------------------------------------------------------------------
  // Canonical `medoracle-common` SKILL.md Tokens
  // ---------------------------------------------------------------------------
  //
  static const Color slate = Color(0xFF4D738F);
  static const Color slateDark = Color(0xFF3A5B74);
  static const Color slateDarkest = Color(0xFF2B4A60);
  static const Color lineBlue = Color(0xFF557C93);
  static const Color terracotta = Color(0xFFB5583A);
  static const Color orangeRed = Color(0xFFC84C27);
  static const Color orangeAccent = Color(0xFFE04E26);
  static const Color cream = Color(0xFFFAF9F5);
  static const Color white = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF1E2A33);
  static const Color doctorInk = Color(0xFF1E252B);
  static const Color grey = Color(0xFF6C757D);
  static const Color line = Color(0xFFD5CFC4);
  static const Color mist = Color(0xFFE8EFF4);
  static const Color mistBorder = Color(0xFFC3D3DE);
  static const Color peach = Color(0xFFFDF1E6);
  static const Color peachBorder = Color(0xFFF3C9A4);
  static const Color sage = Color(0xFFDCE6E2);
  static const Color sageBorder = Color(0xFFBCCDC6);
  static const Color sand = Color(0xFFF3EEE4);
  static const Color sandBorder = Color(0xFFE0D6C3);
  static const Color green = Color(0xFF2D7D68);
  static const Color amber = Color(0xFFC58A1F);
  static const Color headerSubtitle = Color(0xFFF0F5F8);
  static const Color glassFill = Color(0x2EFFFFFF);
  static const Color glassBorder = Color(0x4DFFFFFF);

  //
  // ---------------------------------------------------------------------------
  // Strict AGENTS.md Design Tokens
  // ---------------------------------------------------------------------------
  //

  /// Canvas Background: #FAF9F5 (Warm cream / ecru background)
  static const Color canvasBackground = Color(0xFFFAF9F5);
  static const Color canvas = canvasBackground;

  /// Card Surface: #FFFFFF (Core reasoning cards, white pill buttons)
  static const Color cardSurface = Color(0xFFFFFFFF);
  static const Color card = cardSurface;

  /// Text Primary: #2C2520 (Earth brown text)
  static const Color textPrimary = Color(0xFF2C2520);

  /// Header Text: #4D738F (Soft Slate / Powder Blue for headers)
  static const Color headerText = Color(0xFF4D738F);
  static const Color primary = headerText;
  static const Color headerBg = headerText;

  /// Primary Accent: #E04E26 (Burnt Orange active elements/buttons)
  static const Color primaryAccent = Color(0xFFE04E26);
  static const Color accentDark = Color(0xFFC03C17);

  /// Terracotta used only by the AS4/AS5 primary footer buttons.
  static const Color terracottaAccent = Color(0xFFB5583A);

  /// AS5 review deck palette.
  static const Color reviewCardSurface = Color(0xFFFFFEFA);
  static const Color reviewCardBorder = Color(0xFFD9D5C9);
  static const Color reviewInk = Color(0xFF1E2A33);
  static const Color reviewTabStrip = Color(0xFFEEEBE2);
  static const Color bookmarkRedLight = Color(0xFFFF8A80);
  static const Color bookmarkRedMid = Color(0xFFD93025);
  static const Color bookmarkRedDark = Color(0xFFA01B14);
  static const Color submittedGreen = Color(0xFF2D7D68);
  static const Color cta = primaryAccent;
  // Backward-compatible aliases for primaryAccent (Burnt Orange)
  static const Color primaryMaroon = primaryAccent;
  static const Color maroonDark = accentDark;

  /// Alert Medium: #E89A3E (Ochre / Amber indicators)
  static const Color alertMedium = Color(0xFFE89A3E);
  static const Color amberWarning = alertMedium;
  static const Color amberSurface = Color(0xFFFBF5EB);

  /// Border Subtle: #D6CFC4 (Subtle neutral container outlines)
  static const Color borderSubtle = Color(0xFFD6CFC4);
  static const Color border = borderSubtle;
  static const Color dustyTaupe = borderSubtle;
  static const Color refFieldBorder = borderSubtle;

  //
  // ---------------------------------------------------------------------------
  // Supporting Neutral & Semantic Tokens
  // ---------------------------------------------------------------------------
  //
  static const Color textMuted = Color(0xFF6C757D);
  static const Color textSecondary = Color(0xFF6C757D);
  static const Color secondarySurface = Color(0xFFE8EEF3);
  static const Color lightNeutralFill = Color(0xFFF3EFEA);

  static const Color mutedGreen = Color(0xFF2D7D68);
  static const Color greenSurface = Color(0xFFE2F1EC);

  // Status & Badges
  static const Color successBadgeFill = Color(0xFFE2F1EC);
  static const Color successBadgeText = Color(0xFF2D7D68);
  static const Color urgencyBadgeFill = Color(0xFFFCEEE9);
  static const Color urgencyBadgeText = Color(0xFFE04E26);
  static const Color neutralTagFill = Color(0xFFEFECE6);
  static const Color neutralTagText = Color(0xFF5A626A);

  // Navigation
  static const Color navActive = Color(0xFFE04E26);
  static const Color navInactive = Color(0xFF8C959D);

  //
  // ---------------------------------------------------------------------------
  // Results RS2 Trajectory + What-If Tokens
  // ---------------------------------------------------------------------------
  //
  static const Color rs2Amber = Color(0xFFC58A1F);
  static const Color rs2LowSoft = Color(0xFFD3E8DF);
  static const Color rs2ModerateSoft = Color(0xFFF3E5C3);
  static const Color rs2HighSoft = Color(0xFFF0D3C8);
  static const Color rs2Paper = Color(0xFFFFFBF2);
  static const Color rs2PaperBorder = Color(0xFFE3DCCF);
  static const Color rs2PaperShadowLight = Color(0xFFF3EBDD);
  static const Color rs2PaperShadowDeep = Color(0xFFE8DECD);
  static const Color rs2BinderLight = Color(0xFF6F93AB);
  static const Color rs2RuledLine = Color(0xFFE6DAC6);
  static const Color rs2RuledMargin = Color(0xFFEBBFAE);
  static const Color rs2PlaceholderInk = Color(0xFF9AA6AE);
  static const Color rs2SegmentLabelInk = Color(0xFF6C7A85);
  static const Color rs2HabitMutedSelected = Color(0xFFCFE0EA);
  static const Color rs2HabitMutedIdle = Color(0xFF52667A);
  static const Color rs2SwitchBorderIdle = Color(0xFF8FA7B8);
  static const Color rs2CtaDisabled = Color(0xFFE6C6B9);
  static const Color rs2NotepadCaption = Color(0xFF8A97A1);

  //
  // ---------------------------------------------------------------------------
  // Splash SP1 Reference Tokens
  // ---------------------------------------------------------------------------
  //
  static const Color splashBlobMist = Color(0xFF9DBDD0);
  static const Color splashBlobPeach = Color(0xFFF3C9A4);
  static const Color splashBlobSage = Color(0xFFBCD3CA);
  static const Color splashBlobTerracotta = Color(0xFFE9A07F);
  static const Color splashCardTop = Color(0xB8FFFFFF);
  static const Color splashCardBottom = Color(0x61FFFFFF);
  static const Color splashCardBorder = Color(0xE6FFFFFF);
  static const Color splashCardShadow = Color(0x8C3A5B74);
  static const Color splashTrack = Color(0x2E4D738F);

  //
  // ---------------------------------------------------------------------------
  // Results RS3 Doctor Recommendation Tokens
  // ---------------------------------------------------------------------------
  //
  static const Color rs3PageBg = Color(0xFFF6F4EB);
  static const Color rs3StarGold = Color(0xFFD9A441);
  static const Color rs3AcceptingBorder = Color(0xFFB7DACE);

  //
  // ---------------------------------------------------------------------------
  // Authentication (Login / Sign Up) Reference Tokens
  // ---------------------------------------------------------------------------
  //

  /// Warm parchment sheet that overlaps the slate hero header.
  static const Color authSheet = Color(0xFFF9F6EF);

  /// Soft off-white fill used by pill inputs and social buttons.
  static const Color authInputSurface = Color(0xFFFFFDF8);

  /// Ember call-to-action used by the authentication references.
  static const Color authCta = Color(0xFFB5583A);

  /// Canonical terracotta accent for the intake flow.
  static const Color terraCotta = authCta;

  //
  // ---------------------------------------------------------------------------
  // Assessment Intake Reference Tokens
  // ---------------------------------------------------------------------------
  //

  static const Color intakeSlateDark = Color(0xFF3A5B74);
  static const Color intakeSlateDarkest = Color(0xFF2B4A60);
  static const Color intakeButtonLine = Color(0xFF557C93);
  static const Color intakeMistFill = Color(0xFFE8EFF4);
  static const Color intakeMistBorder = Color(0xFFC3D3DE);
  static const Color intakeSageFill = Color(0xFFDCE6E2);
  static const Color intakeSageBorder = Color(0xFFBCCDC6);
  static const Color intakeSandFill = Color(0xFFF3EEE4);
  static const Color intakeSandBorder = Color(0xFFE0D6C3);
  static const Color intakeInk = Color(0xFF1E252B);
  static const Color intakeLine = Color(0xFFD5CFC4);
  static const Color intakeAutosaveInk = Color(0xFFF0F5F8);
  static const Color intakeMutedInk = Color(0xFF5E7382);
  static const Color intakeButtonInk = Color(0xFF3F6479);
  static const Color intakeFanFill = Color(0xFFDCE8EF);
  static const Color intakeAllergyIcon = Color(0xFF3A6A5A);
  static const Color intakeDrawerSurface = Color(0xFF6A91A8);
  static const Color intakeDrawerBorder = Color(0xFF8FB4C8);
  static const Color intakeCardInk = Color(0xFF3A444C);
  static const Color intakeGhostFill = Color(0xFFEAF1F6);
  static const Color intakeGhostDeepFill = Color(0xFFD6E3EC);
  static const Color intakeRowFill = Color(0xFFF3EFEA);
  static const Color intakeRowBorder = Color(0xFFB7CBD8);
  static const Color intakeSaveButton = Color(0xFFC84C27);

  /// Deep ink used for values typed into authentication fields.
  static const Color authInk = Color(0xFF1E2A33);

  /// Canonical deep ink for primary copy on design-reference surfaces.
  static const Color deepInk = authInk;

  /// Pastel surfaces from the design reference palette.
  static const Color pastelMist = Color(0xFFDCE6ED);
  static const Color pastelSage = Color(0xFFE2ECE9);
  static const Color pastelSand = Color(0xFFF4ECE1);
  static const Color pastelBlush = Color(0xFFF8E5E5);
  static const Color pastelButter = Color(0xFFF9F3DC);

  /// Onboarding reference tokens. These stay in the theme so widget files
  /// never hardcode design-ref hex values.
  static const Color onboardingPeachSurface = Color(0xFFFDF1E6);
  static const Color onboardingPeachBorder = Color(0xFFF3C9A4);
  static const Color onboardingAmber = Color(0xFFF0A56E);
  static const Color onboardingHeartFill = Color(0xFFF6C9A3);
  static const Color onboardingHeartStroke = Color(0xFFE8935A);
  static const Color onboardingSlateLight = Color(0xFF8AACC0);
  static const Color onboardingSlateSoft = Color(0xFF6C8FA3);
  static const Color onboardingSlateDeep = Color(0xFF5C7E94);
  static const Color onboardingMutedInk = Color(0xFF5E7382);
  static const Color onboardingHint = Color(0xFF8DA1B0);
  static const Color onboardingLine = Color(0xFFC9D6DE);
  static const Color onboardingGaugeLow = Color(0xFFD5DEE5);
  static const Color onboardingGaugeHealthy = Color(0xFFBFD8CE);
  static const Color onboardingGaugeMid = Color(0xFFEBD9B8);
  static const Color onboardingGaugeHigh = Color(0xFFE3BFB1);
  static const Color onboardingLabelInk = Color(0xFF334155);
  static const Color onboardingInfoBody = Color(0xFF4A5B66);
  static const Color onboardingCoreBorder = Color(0xFF3E5F77);
  static const Color onboardingVitalsFill = Color(0xFFA8C0D0);
  static const Color onboardingVitalsBorder = Color(0xFF6B8AA0);
  static const Color onboardingHistoryFill = Color(0xFFA8C4B0);
  static const Color onboardingHistoryBorder = Color(0xFF6B9080);
  static const Color onboardingLifestyleFill = Color(0xFFD8C4A0);
  static const Color onboardingLifestyleBorder = Color(0xFF9D8050);
  static const Color onboardingRiskFill = Color(0xFFD8A8A8);
  static const Color onboardingRiskBorder = Color(0xFFA07070);
  static const Color onboardingCounterfactualFill = Color(0xFFD4C77A);
  static const Color onboardingCounterfactualBorder = Color(0xFFA09850);
  static const Color onboardingAgeFill = Color(0xFFE6F0F2);
  static const Color onboardingSexFill = Color(0xFFE4EEE3);
  static const Color onboardingBloodFill = Color(0xFFF4ECE1);
  static const Color onboardingNumberFill = Color(0xFFE6EDF1);
  static const Color onboardingStepperShadow = Color(0xFF36566D);
  static const Color onboardingAgeSubLabel = Color(0xFF4D6573);
  static const Color onboardingFoldSurface = Color(0xFFC7D9E0);
  static const Color onboardingPinHighlight = Color(0xFFFF8A80);
  static const Color onboardingPinMid = Color(0xFFD93025);
  static const Color onboardingPinDeep = Color(0xFF9B1C14);
  static const Color onboardingBmiAbove = Color(0xFF8A5A1F);
  static const Color onboardingBmiHealthy = Color(0xFF3F7A66);
  static const Color onboardingCtaHardShadow = Color(0xFF8A3F27);
  static const Color onboardingRedMargin = Color(0xFFC44536);
  static const Color onboardingParchment = Color(0xFFF2EBDB);
  static const Color onboardingParchmentLight = Color(0xFFF7F1E4);
  static const Color onboardingFoldCrease = Color(0xFF78643C);
  static const Color onboardingTickGreen = Color(0xFF3B8B5A);
  static const Color onboardingPaperInk = Color(0xFF1E293B);
  static const Color onboardingPaperStatus = Color(0xFF64748B);
  static const Color onboardingPaperShadowInk = Color(0xFF1F2D3D);

  /// White copy on the slate hero header.
  static const Color authOnSlate = Color(0xFFFFFFFF);
  static const Color authOnSlateMuted = Color(0xD9FFFFFF); // 85%

  /// Translucent glass pill used for the "Back to login" action.
  static const Color authGlassFill = Color(0x26FFFFFF); // 15%
  static const Color authGlassBorder = Color(0x66FFFFFF); // 40%

  /// Slate tints for rings, dividers, badges and secondary copy.
  static const Color authSlateTint = Color(0x1A4D738F); // 10%
  static const Color authSlateRing = Color(0x264D738F); // 15%
  static const Color authSlateDivider = Color(0x334D738F); // 20%
  static const Color authSlateHint = Color(0x8C4D738F); // 55%
  static const Color authSlate80 = Color(0xCC4D738F); // 80%
  static const Color authSlate85 = Color(0xD94D738F); // 85%

  /// Reference shadows for pill fields, the sheet and the ember CTA.
  static const Color authFieldShadow = Color(0x8C4D738F); // 55%
  static const Color authFieldShadowSoft = Color(0x244D738F); // 14%
  static const Color authSheetShadow = Color(0x731E2A33); // 45%
  static const Color authCtaShadow = Color(0xB3B5583A); // 70%

  //
  // ---------------------------------------------------------------------------
  // Design Reference Compat Tokens
  // ---------------------------------------------------------------------------
  //
  static const Color refInk = textPrimary;
  static const Color refPlum = primaryAccent;
  static const Color refPlumLight = primaryAccent;
  static const Color refPlumDark = maroonDark;
  static const Color refSubtitle = textMuted;
  static const Color refMint = greenSurface;
  static const Color refAutosaveCircle = Color(0xFF8FC4A8);
  static const Color refAutosaveTick = Color(0xFF1A4D37);
  static const Color refProgressIdle = Color(0x38FFFFFF);
  static const Color refProgressActive = onPlum;

  static const Color refCanvasTop = borderSubtle;
  static const Color refCanvasMid = canvasBackground;
  static const Color refCanvasBottom = canvasBackground;

  static const Color refGlowA = Color(0xFF8C92AC);
  static const Color refGlowB = Color(0xFFC3C7D8);
  static const Color refControlAccent = headerText;
  static const Color refControlTrackIdle = Color(0xFFD9D2DC);
  static const Color refControlDivider = Color(0xFFECE7EE);

  static const Color refBandStatus = Color(0xFFDFF0E6);
  static const Color refBandSubtitle = Color(0xFFDDD8E4);
  static const Color refDeltaSurface = Color(0xFFDFF0E6);
  static const Color refPillBorderIdle = Color(0xFFCFC5CE);
  static const Color refPillSurfaceIdle = Color(0xFFF3EDF2);
  static const Color refBarSurface = Color(0xC7F8F6F9);

  static const Color refCardRing = borderSubtle;
  static const Color refCardShadow = Color(0x0F2C2520);
  static const Color onPlum = Color(0xFFFFFFFF);

  static const Color headerShadow = Color(0x334D738F);
  static const Color headerHighlight = Color(0x24FFFFFF);
  static const Color controlShadowStrong = Color(0x26E04E26);
  static const Color controlShadowSoft = Color(0x1A2C2520);
  static const Color focusRing = Color(0x40E04E26);
  static const Color segmentShadowSelected = Color(0x40E04E26);
  static const Color segmentShadowIdle = Color(0x1AE04E26);
  static const Color glassPillShadow = Color(0x1A4D738F);
  static const Color ctaBorder = Color(0x38FFFFFF);
  static const Color segmentIdleFill = Color(0x9EFFFFFF);

  //
  // ---------------------------------------------------------------------------
  // Gradients
  // ---------------------------------------------------------------------------
  //
  static const LinearGradient canvasGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [canvasBackground, canvasBackground],
  );

  static const LinearGradient ctaGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [primaryAccent, primaryAccent, maroonDark],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient segmentSelectedGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [primaryAccent, maroonDark],
  );

  static const LinearGradient ctaGlossGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x3DFFFFFF), Color(0x05FFFFFF)],
  );

  static const LinearGradient progressActiveGradient = LinearGradient(
    colors: [refProgressActive, refProgressActive],
  );

  static const LinearGradient pillGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xF2FFFFFF), Color(0x00FFFFFF)],
  );

  static const LinearGradient headerSheenGradient = LinearGradient(
    begin: Alignment(-0.342, -0.94),
    end: Alignment(0.342, 0.94),
    colors: <Color>[Color(0x1AFFFFFF), Color(0x00FFFFFF), Color(0x00FFFFFF)],
    stops: <double>[0.0, 0.45, 1.0],
  );

  static const RadialGradient headerGlowGradient = RadialGradient(
    center: Alignment(0.8, -1.2),
    radius: 4.5,
    colors: <Color>[Color(0x4D4D738F), Color(0x004D738F)],
    stops: <double>[0.0, 0.55],
  );

  //
  // ---------------------------------------------------------------------------
  // Onboarding Design Tokens (from Lovable Reference)
  // ---------------------------------------------------------------------------
  //
  /// Brand circle and primary CTA maroon (#A82D38)
  static const Color onboardingMaroon = Color(0xFFA82D38);

  /// Overline categories (WELCOME, A COMPLETE PICTURE, LOOK AHEAD) (#C95D3B)
  static const Color onboardingOverline = Color(0xFFC95D3B);

  /// Titles: #1B2533 (Deep charcoal / slate)
  static const Color onboardingTitle = Color(0xFF1B2533);

  /// Subtitles & body descriptions: #64748B
  static const Color onboardingBody = Color(0xFF64748B);

  /// Background ambient glows
  static const Color onboardingAuraTopLeft = Color(0xFFFBF0ED);
  static const Color onboardingAuraBottomRight = Color(0xFFFCF4EE);

  /// Soft pink pill background for icons & illustrative badge (#FCEEEB)
  static const Color onboardingBadgeFill = Color(0xFFFCEEEB);

  /// Silhouette body tone (#F7E5E1)
  static const Color onboardingSilhouette = Color(0xFFF7E5E1);
  static const Color onboardingSilhouetteStroke = Color(0xFFE8C9C1);

  /// ECG & active chart line (#A82D38)
  static const Color onboardingEcgLine = Color(0xFFA82D38);

  /// Inactive chart trajectory path & dashed lines (#94A3B8)
  static const Color onboardingInactiveLine = Color(0xFF94A3B8);

  /// Slider active track (#DE6B48)
  static const Color onboardingSliderActive = Color(0xFFDE6B48);
  static const Color onboardingSliderInactive = Color(0xFFE2E8F0);

  /// Pagination dots
  static const Color onboardingDotActive = Color(0xFFA82D38);
  static const Color onboardingDotInactive = Color(0xFFCBD5E1);

  /// Subtle card borders & dividers
  static const Color onboardingCardBorder = Color(0xFFEDE7E1);
  static const Color onboardingCardSurface = Color(0xFFFFFFFF);
  static const Color onboardingSkipBorder = Color(0xFFE2E8F0);
  static const Color onboardingSkipText = Color(0xFF475569);
}

