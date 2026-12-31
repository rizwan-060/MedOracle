---
name: medoracle-auth-dashboard
description: Splash, Log in, Sign up and Dashboard home screens in Flutter, plus how they connect to the rest of the flow. Use with medoracle-common.
---

# MedOracle · Splash, Auth, Dashboard (Flutter)
Read `medoracle-common` first. Files `splash_screen.dart`, `login_screen.dart`, `signup_screen.dart`, `dashboard_screen.dart`.

## Splash (ignore if told "skip splash")
Cream base 0xFFFAF9F5 with soft blurred colour patches (mist blue, peach, sage, small warm terracotta glow; `ImageFiltered` blur ~46) and one frosted glass card (white 36% -> 10% gradient, 1px white@55% border, radius 32, `BackdropFilter` blur 26). Inside: "MedOracle" Newsreader 700 48 ("Med" slate, "Oracle" italic terracotta), tagline "Understand your health, one clear step at a time." 15/23, small loading bar 72x5. Footer text "Decision support only · not a diagnosis" 12. No logo. Tap -> /login.

## Log in / Sign up
Keep the existing layouts and copy from the design. Use `AppHeader`-style top area, cream body, terracotta main button, text fields white with slate focus border. Sign up/Log in success -> /ob1 (new user) or /home (existing). (Sign up is no longer reached from OB6.)

## Dashboard "Home"
Cream background, bottom navigation bar (white, top border E5DFD5, active item orangeRed). Sections in order: greeting/summary card with "High urgency" pill and "View Full Report" button -> /rs1; "Quick actions" (first card highlighted); two small cards side by side: **"Simulate Lifestyle"** ("See how habits lower risk") -> **/rs2**, and **"Find Specialists"** ("Match with the right doctor") -> /rs3; "Recent assessments" list (Type 2 Diabetes Check Oct 15, General Wellness Sep 22) with "See all".

## DO NOT
Link Simulate Lifestyle to the old Counterfactual Simulator (/rs5 is not linked from Home); add extra tabs.
## Check yourself
Simulate Lifestyle opens Trajectory + What-if; Find Specialists opens Doctor Recommendation; View Full Report opens Full Report.
