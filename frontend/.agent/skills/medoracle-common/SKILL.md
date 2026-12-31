---
name: medoracle-common
description: Shared design rules for every MedOracle Flutter screen (colours, fonts, header, footer, spacing, naming, links). Read this FIRST before building or editing any screen.
---

# MedOracle · Common rules (Flutter / Dart)

Design baseline: **390 x 844 logical px** phone. Build with `Column`/`Expanded`/padding so it also fits 360-430 wide. Never hard-code the screen width. Build EXACTLY what the screen skill says. Do not redesign, "improve", add or skip anything.

## 1. Project layout
```
lib/
  core/theme/app_colors.dart   // colours below
  core/theme/app_text.dart     // text styles below
  core/widgets/app_header.dart // shared header
  core/widgets/app_footer.dart // shared footer (Back + Next)
  core/widgets/pill_button.dart
  core/routes.dart             // go_router
  features/splash|auth|onboarding|assessment|results|dashboard/
```
Packages: `google_fonts`, `go_router`. One screen = one file, snake_case, class suffix `Screen` (e.g. `ob1_welcome_screen.dart` -> `Ob1WelcomeScreen`).

## 2. Colours (use ONLY these, as `AppColors.*` consts)
| Name | Hex | Use |
|---|---|---|
| slate | 0xFF4D738F | header, selected chips, main blue |
| slateDark | 0xFF3A5B74 | body text on light, borders |
| slateDarkest | 0xFF2B4A60 | strongest text blue |
| lineBlue | 0xFF557C93 | outline buttons on Assessment 2A/2B, Doctor screen |
| terracotta | 0xFFB5583A | the ONE main "Next/Continue/Submit" button |
| orangeRed | 0xFFC84C27 | Save Record, Call Clinic only |
| orangeAccent | 0xFFE04E26 | Assessment 3 + button, selected Head pin, Next |
| cream | 0xFFFAF9F5 | screen background |
| white | 0xFFFFFFFF | cards, footer |
| ink | 0xFF1E2A33 | main text (Doctor screen uses 0xFF1E252B) |
| grey | 0xFF6C757D | secondary text |
| line | 0xFFD5CFC4 | footer top line, light borders |
| mist / mistBorder | 0xFFE8EFF4 / 0xFFC3D3DE | accordions, unselected cards |
| peach / peachBorder | 0xFFFDF1E6 / 0xFFF3C9A4 | "Past surgery" tile |
| sage / sageBorder | 0xFFDCE6E2 / 0xFFBCCDC6 | "Known allergies" tile |
| sand / sandBorder | 0xFFF3EEE4 / 0xFFE0D6C3 | notes pill |
| green | 0xFF2D7D68 | ticks, "low/good" |
| amber | 0xFFC58A1F | "Moderate" risk |
Rules: text must be dark and readable (never light grey). Terracotta only on the main CTA. Cards must not blend into the cream background (use tint or border).

## 3. Fonts (`GoogleFonts`)
- Lexend: all UI text (default body 14/20, subtitle 14/20 colour 0xFFF0F5F8).
- Newsreader 700: titles and big headings (header title 24/28).
- Plus Jakarta Sans: card text on Assessment 2A/2B and the Doctor screen.
No other fonts. No emojis.

## 4. Shared header (`AppHeader`)
- Height **207**, colour slate, radius `BorderRadius.vertical(bottom: Radius.circular(40))`, padding top 52 / sides 24 / bottom 36. The 52 top already covers the status bar: do not add SafeArea on top again. Status bar icons light.
- Row 1: 3 columns `44 | flexible | 44`. Left = back button: 44x44 circle, transparent, **1.5 px white border**, white chevron-left icon 22px. Middle = progress bars (only when `steps` given): each 4 tall, fully round, gap 6, max total width 150, centred; done = white, not done = white at 35%. Right = empty 44.
- Title: margin top 28, Newsreader 700 24/28 white. Subtitle: margin top 6, Lexend 14/20, 0xFFF0F5F8.
- "Autosaved" line (Assessment only): small white check icon 14px + text, gap 6.
- Params: `title`, `subtitle`, `backRoute`, `stepsDone?`, `stepsTotal?`, `autosaved`.

## 5. Shared footer (`AppFooter`)
Height **69**, white, 1 px top border (Assessment: `line`), padding 12 top, 20 sides, gap 12. Left "Back" 114x44 outline pill; right "Next" 224x44 pill 14px bold white text. Pills are fully round (`StadiumBorder`). Onboarding uses a different full-width CTA (see onboarding skill).

## 6. Main CTA button (onboarding/results)
Full width, height 56, `StadiumBorder`, terracotta, white Lexend 700 16, shadow `0 10 20 -12` terracotta @70%.

## 7. Navigation rules
- Back arrow = previous screen. Next/Continue = next screen. No other links.
- Use `context.go('/route')`. Routes: `/splash /login /signup /ob1../ob6 /as2a /as2b /as3 /as4 /as5 /rs1 /rs2 /rs3 /rs4 /rs5 /home`.
- Main flow: ob1 -> ob2 -> ob3 -> ob4 -> ob5 -> ob6 -> as2a -> as2b -> as3 -> as4 -> as5 -> rs1 (full report) -> rs2 (trajectory + what-if) -> home.
- Extras: rs1 "Book a cardiology visit" -> rs3; home "Simulate Lifestyle" -> rs2; rs4 has NO "View risk trajectory" button.

## 8. Behaviour rules
- First paint (before any tap) must already show the state the screen skill describes.
- Use `StatefulWidget` or Riverpod, plain state. Keep animations short (<= 900 ms) and respect reduced motion.
- Every tappable thing >= 44x44.
- Never change text wording or numbers.

## 9. DO NOT
Bottom tab bars (except Dashboard), gradients (unless stated), pure black, extra sections, extra links, other fonts/colours.

## 10. Check yourself
Header is 207 tall with round bottom corners; footer 69 tall; fonts are Lexend/Newsreader; only terracotta on the main CTA; every back/next goes where section 7 says.
