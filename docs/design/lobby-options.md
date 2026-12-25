# Big Business lobby review

The fan, gold title and purple room establish a playful tabletop game. The shift to uniform violet rectangles and dark utility panels weakens that identity right where players make decisions. Keep the scene and borrow the printed shares’ visual language for the controls.

## Current screen scorecard

Judgments based on the tall lobby, More and Help captures and the Godot UI source.

| Area | /10 | Reason |
|---|---|---|
|Hierarchy|7|Play stands out. The next four choices look interchangeable.|
|Composition|7|Strong central silhouette, crowded lower edge.|
|Typography|8|Distinct display face and legible body family. Small dock labels lose presence.|
|Spacing and alignment|7|Even grid, tight gap between actions and dock.|
|Color and contrast|6|Gold reads clearly. Connection status recedes against the rays.|
|Component consistency|5|The cards, dock and sheets use different outlines and depth.|
|Usability|7|Direct access to modes. Play leaves matchmaking implicit.|
|Accessibility|Unverified|Check focus order, text scaling, contrast and keyboard clearance on device.|
|Identity|9|The fan and dimensional title are recognizable at a glance.|
|Perceived quality|6|The finish drops between the hero art and the first sheet.|

## First three changes for A

| Priority | Element | Problem | Impact | Recommendation |
|---|---|---|---|---|
|P1|Play|Ambiguous destination|Unclear whether it starts an online game|Use Quick play and retain gold. Show finding, cancel and retry states. Preserve first-game tutorial routing.|
|P1|Secondary buttons|Four identical fills|Slow visual search|Use cream faces with colored icon bands and explicit labels. Keep room actions together.|
|P1|Sheets|Generic purple surfaces|Weak connection to the originating control|Repeat its band color in the header, keep a consistent close target and use ink on cream for content.|

## Implementation notes

At 360 logical pixels wide, start with 14 side margins, 8 gaps, 48 minimum action height and 64 for Quick play. Use 10–12 corner radii, 2 ink outlines and a 3 lower edge. Use Archivo Black at 22 for titles and Nunito Sans ExtraBold at 15–16 for actions. Pair cream #FFF8E4 with ink #180F2D. Reserve gold #FFCC45 for the main action. Use labeled line icons. Keep red separate from errors by adding an explicit message and warning symbol. Press down 2 pixels over 90 ms. Lift sheets over 200 ms and skip movement when reduced motion is active.

Quick wins include moving routine connection status into the profile, keeping failures visible above Play, using one dock icon weight and aligning close controls. Keep existing notification badges and native safe areas. On short screens reduce scene whitespace before shrinking targets.

For production, reuse the shared button and sheet builders with lobby-specific styling. Test long room codes, invalid entry, keyboard lift, waiting and ready states, and full rules navigation. Compare A and C with first-time players on finding a private game. The prototype shows representative content and omits live flows.
