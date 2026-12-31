---
name: medoracle-results
description: Exact layout, text and links of the Results screens in Flutter: full report, trajectory + what-if, doctor recommendation, explainable AI reasoning. Use with medoracle-common.
---

# MedOracle · Results (Flutter)
Read `medoracle-common` first. Files `rs1_full_report_screen.dart`, `rs2_trajectory_what_if_screen.dart`, `rs3_doctor_recommendation_screen.dart`, `rs4_explainable_ai_screen.dart`.
Header on these: **no progress bars, no "Autosaved"**.

## RS1 Full report ("Your results" / "Here is what we found from your details.")
Back -> /as5. Scrolling area, 20 px side padding; first paint = everything visible (a gentle reveal may play on mount: ring, coat, finding, counter).
- Top row: LEFT "Doctor to See" (Newsreader 20) + coat drawing 84x63 + hint "Tap the coat to meet your specialists." Tap -> coat halves slide apart, hint "These specialists match your result.", panel opens: card E2ECE9 "Cardiologist · start here" + reason + "Best seen within the next 1–2 weeks"; card F4ECE1 "Endocrinologist · later"; "Bring with you: your blood pressure and cholesterol numbers."; button "Book a cardiology visit" (48 tall, slate, radius 12) -> /rs3. RIGHT "How sure we are" + 72px ring "88.5%" (slate arc on DCE6ED) + "Tap to see why." -> bubble (DCE6ED, 1.5px slate border).
- "MAIN FINDING" tag (F8E5E5), h2 "Coronary Artery Disease Risk" Newsreader 34/40, paragraph 16/25.
- "Multiple Reports" shop: sand box with 2px slate border, sign board button ("4 READY"), striped awning (FFFDF8/F9F3DC), shutter "Tap to collect reports" that slides up; tabs Cardiology / Endocrinology / Pathology / General Medicine with report cards (checked, key takeaway, next step); counter ledge "COUNTER 3".
- End of scroll: CTA "See how my risk could change" (terracotta, 56) -> /rs2. No fixed footer.

## RS2 Trajectory + What-if ("Your next 12 months" / "How your heart risk could change.")
Back -> /rs1. Column: header, scrolling main (padding 14/20), footer.
- Risk readout: word (Newsreader 36 bold: Low green, Moderate amber, High terracotta) left; right text ("Down from High today" / "Tap a habit to add it" / "A little lower than today"). 3-segment bar (segments 10 tall, gap 4; current solid, others soft: Low D3E8DF, Moderate F3E5C3, High F0D3C8), hollow "Today" dot at High end, sliding 20px marker. Labels Low/Moderate/High 11.5.
- "My plan" notepad: paper FFFBF2, 7 binder rings, ruled lines every 22px (E6DAC6), red margin (EBBFAE), title "My plan" Newsreader italic + "NEXT 12 MONTHS". Placeholder "Your first habit goes here…".
- 5 habit switches (2 columns, 58 tall, radius 14; off = E8EFF4/C3D3DE, on = slate with white text): Quit smoking (7), Blood pressure (5), Lose weight (4), Walk daily (3), Eat healthier (2) full width. Score 29 minus picked (min 1): <10 Low, 10-19 Moderate, else High. First paint: Quit smoking + Walk on.
- Footer button: "Save my plan" terracotta -> /home (when >=1 picked), else "Pick a habit to start" disabled E6C6B9.

## RS3 Doctor recommendation ("Find a Specialist" / "Ranked by match, rating and distance")
Back -> /rs1. Page bg F6F4EB, Plus Jakarta Sans. Banner (E8EEF3, radius 18) "Based on your recent assessment, we recommend consulting a Cardiologist." + info button that opens a note. Top-match card (white, radius 22, 2px lineBlue ring, "Top match" pill): Dr. Sarah Khan, FCPS - Interventional Cardiologist - 4.9 (120 reviews) - "Accepting Patients" green pill - Punjab Institute of Cardiology, Jail Road · 2.5 km away - "Call Clinic" (orangeRed) + "Directions" (white). Second card (1px ring): Dr. Tariq Mahmood, MD - General Cardiologist - 4.7 (85) - "Next available: Tomorrow" - Hameed Latif Hospital, Ferozepur Road · 4.1 km away. Bottom white button "Search Other Specialties".

## RS4 Explainable AI reasoning
Long scroll with check cards (Symptom Check 86% sure, Family & History Check 91% sure, Lab Numbers Check High match). At the bottom: disclaimer text, then ONLY the white "Back to results" button (margin-top 16). **There is no "View risk trajectory" button.**

## DO NOT
Add a footer to RS1; add links not listed; show progress bars; add the removed trajectory button to RS4.
## Check yourself
RS1 CTA terracotta -> /rs2; RS2 has 3-segment bar + notepad + 5 switches; RS3 first card has thick outline; RS4 has no trajectory button.
