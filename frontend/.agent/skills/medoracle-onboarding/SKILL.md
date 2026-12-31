---
name: medoracle-onboarding
description: Exact layout, text and behaviour of Onboarding screens 1-6 (welcome, AI care team, about you, body, habits, your path) in Flutter. Use with medoracle-common.
---

# MedOracle · Onboarding (Flutter)
Read `medoracle-common` first. Files: `ob1_welcome_screen.dart`, `ob2_ai_care_team_screen.dart`, `ob3_about_you_screen.dart`, `ob4_body_screen.dart`, `ob5_habits_screen.dart`, `ob6_path_screen.dart`.

## Shared on all 6
- `AppHeader` with **6** progress bars, `stepsDone` = screen number (OB1=1 ... OB6=6). No "Autosaved".
- Body background cream. Footer = one full-width terracotta CTA (common section 6) with padding 12 top, 24 sides, 32 bottom. It is a link, not a footer bar.
- Back arrows: OB1 -> previous/none, OB2 -> OB1, OB3 -> OB2, OB4 -> OB3, OB5 -> OB4, OB6 -> OB5. CTA goes to the next OB (OB6 -> /as2a).

## OB1 Welcome (CTA -> OB2)
Welcome screen with the app intro. Keep the existing copy and artwork. CTA text from design.

## OB2 "Your AI Care Team" (CTA "Tell us about you" -> OB3)
- Subtitle: "5 specialized agents working for your health."
- Centre a 330x330 circle: dashed outer ring (slate @38%, rotating slowly), dotted inner ring, a hexagon "Consensus Engine" core (104px, fill 6C8FA3, white layers icon + 10px label) and **5 agent shapes** (64px, 88px wide label 10.5 bold, colour pairs fill/border): Vitals & Biometrics (circle, A8C0D0/6B8AA0), Medical History (rounded square, A8C4B0/6B9080), Lifestyle & Habits (hexagon, D8C4A0/9D8050), Risk & Diagnostic (heart-ish, D8A8A8/A07070), Counterfactual Simulator (blob, D4C77A/A09850). Agents fly in one by one (every 750 ms) then float gently.
- Tap an agent or the core: line to centre gets bolder and the card below changes. Card: white-warm 0xFFFFFDF8, radius 16, min height 112, title Newsreader 700 19, body 14/21 colour 0xFF4A5B66. Default text "Meet your care team" / "Tap an agent or the core to see how your care team works together."

## OB3 "Let's start with you" (subtitle "One quick question at a time."; CTA changes)
- 3 sticky notes at top (104 wide, min 92 tall, rotate -1.4/1.2/-0.9 deg, tints E6F0F2 / E4EEE3 / F4ECE1, red pin on top): Age, Sex, Blood type; empty = dashed outline with "—".
- Question card below (min 262): Q1 "How old are you?" stepper - / number (Newsreader 40) "years old" / + (range 18-100, start 30, 44px slate round buttons). Q2 "What is your sex?" 3 tiles Male/Female/Other (64 tall, radius 18; selected = 3A5B74 fill, white text). Q3 "Blood type" (+ "optional" pill) 8 round-ish buttons A+ A- B+ B- AB+ AB- O+ O-, grid 4 across, 64px.
- CTA text: "Add my age" -> "Add my sex" (disabled until chosen) -> "Add blood type" or "Skip for now". After each, the note fills with a check, card slides out/in (280 ms). Final state "Your notes are ready"; CTA "Add my body details" -> OB4.

## OB4 Body (CTA -> OB5) / OB5 Habits (CTA -> OB6)
Keep the existing controls and copy. Follow the common header/CTA rules; back arrows as above.

## OB6 "Your path from here" (CTA **"Start my assessment"** -> /as2a)
- Subtitle "Three milestones built your assessment."
- Zig-zag of 3 paper sheets 172x116 (warm 0xFFFDF8, red margin lines, folded corner, ruled lines): "Profile - Complete" (green tick 24px, 3B8B5A), "Clinical History - Pending", "AI Assessment - Pending". Positions: x 0 / 108 / 0 and y 0 / 160 / 320; dotted slate path behind. They flip in one by one (0.2s, 0.6s, 1.0s); tap anywhere replays.

## DO NOT
Change copy; add skip buttons; use tab bars.
## Check yourself
6 bars, correct number filled; terracotta CTA full width; OB6 button says "Start my assessment" and opens Assessment 2A.
