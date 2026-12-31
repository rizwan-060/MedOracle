---
name: medoracle-assessment
description: Exact layout, text, states and links of Assessment 2A, 2B, 3, 4 and 5 (clinical status, meds and family, symptoms, labs and vitals, review and confirm) in Flutter. Use with medoracle-common.
---

# MedOracle · Assessment (Flutter)
Read `medoracle-common` first. Files `as2a_clinical_status_screen.dart`, `as2b_meds_family_screen.dart`, `as3_symptoms_screen.dart`, `as4_labs_vitals_screen.dart`, `as5_review_confirm_screen.dart`.

## Shared
- `AppHeader` with **5** bars + "Autosaved". Bars filled: 2A=2, 2B=2, 3=3, 4=4, 5=5. Subtitle is "Autosaved" (with check).
- Footer: Back 114x44 + Next 224x44, 69 tall, white, top line. Scrollable screens: footer stays at bottom of the scroll content (AS2B-AS5) or fixed (AS2A).
- Text dark and readable. Section dividers are solid 2 px slate (not faint).
- Back/Next: 2A (back /ob6, next /as2b) · 2B (back /as2a, next /as3) · 3 (back /as2b, next /as4) · 4 (back /as3, next /as5) · 5 (back /as4, Submit -> /rs1).

## AS2A "Clinical status" (Plus Jakarta Sans cards) - 3 states
Footer Next "Continue to medications" is **disabled** (grey 0xFFD5CFC4 @60%, text grey) until a condition exists or user is Done; then terracotta.
- **Empty (first paint):** one white card 350 wide, centred vertically between header and footer: radius 24, border `line`, soft shadow. h3 "Current Health Conditions" 17/25 w800; text "Add any health issues you are currently dealing with." 13/20 grey; search field 316x48 (white, 1px lineBlue, radius 16, hint "Search or add conditions..."); two pills: "Done adding" 150x44 slate, "I don't have any" 154x44 white with 2px lineBlue border. Nothing else (no surgery/allergy tiles).
- **Adding:** condition cards 108x148 (radius 16, 1px lineBlue, first tinted DCE8EF) fanned with ~±5.6° tilt, each with × remove; search box; one full-width "Done adding" slate pill 316x44.
- **Done:** mist accordion (radius 22) "N Health conditions added" with green check, chevron, pencil; open by default, chips below (white, h34). Then two tiles 168x180: "Past surgery" (peach) and "Known allergies" (sage), each with 54px white icon circle, label, "Tap to add"/"N added", white "+" badge. Then pill 350x56 sand "+ Add additional notes (Optional)". Tiles open a bottom sheet (white, radius 24 top, 265 tall, scrim 0x1E252B @45%): title, input, chips, "Add" 167x44 slate + "Done" 171x44 outline.
- Add/Done buttons are slate, never terracotta.

## AS2B "Medications & family"
- Header title "Medications & family". Sections "Current Medications" and "Family History" (17/22 w800). Each = stacked pile: top card white 350x88, radius 14, 1.5px lineBlue border, shadow; two ghost cards behind (EAF1F6 at +16px scale .95, D6E3EC at +32px scale .9). Top texts "Amlodipine (5mg, Once Daily)" / "Father (Heart Attack, 52 yrs)". Under it white pill "3 Medications • Tap to expand" / "2 Records • Tap to expand". Tap expands to rows (F3EFEA, border B7CBD8, × button) + "Show less". Defaults: meds Amlodipine 5 Once Daily, Metformin 500 Twice Daily, Atorvastatin 20 At Night; family Father Heart Attack 52, Mother Type 2 Diabetes 61.
- Bottom drawer "Add to your history": colour 0xFF6A91A8, top radius 24, 2px top border 8FB4C8, white text, handle 44x5. Tabs Medication | Family Record (first paint: Family, drawer open). Family: Relative dropdown, Age stepper (52), Condition text. Medication: name, "How often" dropdown, Dose stepper (5-2000 step 5). "Save Record" 350x50 orangeRed. Inputs white, 1.5px 3F6479 border, radius 12, 48 tall.
- **Footer below the drawer:** Back + "Next: Symptoms" (terracotta) -> /as3.

## AS3 "How you're feeling"
Intro text 13/18 slateDark. "Symptoms": Newsreader 26, search pill 342x56 with 40px orangeAccent + button, hint text, chips (white, 1px slate@70%). Start chip "Headache". Divider 2px slate. "Location": body figure 342x210 with 5 pins (Neck, Arm, Head, Chest, Abdomen, 84x36); selected = orangeAccent fill, white text; first paint Head. Divider. Card "Severity/Duration" 342x215 (white, radius 24): tabs Severity|Duration, − / big number (Lexend 40, start 4) / + (+ filled slate). Card "Triggers": chips Stress (selected), Activity, Lack of sleep, Food, Weather, dashed "+ Add trigger". Notes pill "+ Add additional notes (Optional)" 342x48, 2px slate. Footer Next "Next: Labs & Vitals" orangeAccent.

## AS4 "Labs & vitals"
"Optional" pill + text "Add what you have and skip the rest. Tap a row to open it." Three accordion cards 350 wide (white, radius 24, soft shadow) each with Newsreader 21 title, status, Open/Close pill: "Heart Vitals" ("2 of 2 added", BP steppers 120/80), "Blood Test Results" (OPEN first paint, "3 of 6 added"), "Lab Record Details" ("Not added yet": date, lab name, upload report). Blood fields (underline-only inputs, 2px bottom line, hint "Tap to enter", unit right, "Ref:" line 12px): HbA1c 5.4 % (< 5.7%), Total Cholesterol 195 mg/dL (< 200), HDL 52 (> 40), LDL empty (< 100), Serum Creatinine empty (0.6 to 1.3), Fasting Blood Glucose empty (70 to 99). Footer Next "Next: Review & Confirm" terracotta.

## AS5 "Review your data"
Swipeable deck of 4 stacked cards (front 350x500, 0xFFFFFDFA, radius 20, border D9D5C9; back cards smaller, lower). Swipe >60 px, spring animation; arrow buttons (44px circle) + 4 dots (active 24x10). Cards: "1. Symptoms" (edit -> /as3), "2. Clinical Status & History" (-> /as2b), "3. Labs & Vitals" (-> /as4), "4. Lab Record Details" (-> /as4). Each has a pencil icon top-right; uppercase section labels 11.5 w600; values 15 w600; LDL badge "High" in terracotta tint, Penicillin chip terracotta tint. Footer: Back + "Submit Assessment" terracotta -> shows green "✓ Submitted" ~1 s then /rs1. Header 5 bars all filled.

## DO NOT
Show surgery/allergy tiles before Done adding; use terracotta for Done/Add; use light grey text; make the AS5 list flat.
## Check yourself
2A card centred; 2B drawer mid-blue with footer under it; AS3 dividers solid; AS4 only blood-test card open; AS5 has 4 cards + dots; every Back/Next matches the list above.
