<p align="center">
  <img src="assets/小狗形象预览-扁平手绘-v2.png" width="152" alt="pupu with floppy ears and eyes closed">
</p>

<h1 align="center">pupu Keyboard Warrior</h1>

<p align="center"><a href="README.md">简体中文</a> · <strong>English</strong></p>

<p align="center">You type. pupu types along. You play music. On go the headphones. And hey, that assignment is due soon.</p>

<p align="center">macOS 14+ · Apple Silicon · Swift · AppKit · SwiftUI</p>

[Build and run](#build) · [Keyboard input](#keyboard) · [Animation](#motion) · [Draw your own pet](#customize)

<a id="build"></a>

## Build and run

You’ll need **an Apple Silicon Mac running macOS 14.0 or later**. The build uses the Swift compiler and tools bundled with macOS. There are no third-party dependencies.

1. If you don’t have the Xcode Command Line Tools, run `xcode-select --install` in Terminal and finish the installation.
2. Clone the repository or choose **Code → Download ZIP** on GitHub and unzip it. In Terminal, change to the directory containing `build.sh`.
3. If pupu is running, choose **退出 pupu键盘侠** (Quit) from the paw menu. Then run the following command.

   ```sh
   bash build.sh && open "./pupu键盘侠.app"
   ```

The script writes `pupu键盘侠.app` to the repository root and replaces that copy on subsequent builds. If you copied the app to Applications, replace that copy when you update.

**First run.** The app’s menus are in Chinese. Click the paw in the menu bar and choose **试敲按键…** (Test Keys). Keep the window in front and press A and P. This test works without Input Monitoring. To type along in other apps, choose **启用输入监控…** (Enable Input Monitoring), grant access when prompted, and reopen pupu.

## What pupu does

Drag pupu to a corner of your Mac desktop. Turn on **鼠标穿透** (Click Through) to click the windows behind the puppy. To move pupu again, open the paw menu in the menu bar and turn that option off.

- **Types along with you.** Each paw reaches for its side of the miniature keyboard. Type quickly and pupu’s ears bounce as its cheeks turn pink.
- **Listens along.** When pupu detects playback, headphones appear and musical notes float by. They fade away when the sound stops.
- **Keeps track of deadlines.** Click the reminder icon beside pupu to see events and tasks by date. Click the little dog face on a row to turn it mint green. Click again to undo.

## Deadline reminders

In the paw menu, turn on **DDL 提醒 · 日历** (Calendar), **DDL 提醒 · 提醒事项** (Reminders), or both.

- **Date range.** The panel covers today and the next seven days. The icon appears beside pupu when that period contains a calendar event or an incomplete reminder with a due date.
- **Completion marks.** Click a dog face to mark an item complete locally. Marks survive restarts. They leave Calendar and Reminders unchanged and don’t cancel that day’s notifications.
- **Notifications.** Only today’s items trigger alerts. Click an alert to open the source app. Alerts can include titles and times. Adjust notification previews in macOS if you want to hide them.

## Permissions and privacy

| Feature | Permission | How pupu uses it |
| --- | --- | --- |
| Typing in other apps | Input Monitoring | Reads key codes and repeat flags for animation. It doesn’t save what you type. |
| Headphones and notes on macOS 14.2 or later | System Audio Recording | Checks for sound in real time without saving audio. Videos and other sounds can trigger the animation too. |
| Music detection on macOS 14.0–14.1 | Automation | Checks the playback state of Apple’s Music app only. |
| Deadline panel | Calendar and Reminders, granted separately | Reads the selected sources through EventKit. macOS requests full access, but pupu only reads these items. |
| Same-day alerts | Notifications | Displays local alerts and remembers recently delivered items to avoid duplicates. |

No account is required. Window position, preferences, completion marks, and notification history stay on your Mac. Each completion mark stores a hashed item identifier and a date, leaving out the task title.

## Troubleshooting

### Why do the paws move only in the test window?

Look for **输入监控已启用** (Input Monitoring Enabled) in the paw menu. Rebuilding can change the app’s ad hoc signature, so macOS may need fresh authorization even if the switch still appears to be on.

1. Quit pupu. Open **System Settings → Privacy & Security → Input Monitoring**.
2. Select **pupu键盘侠** and click the minus button to remove that entry.
3. Click the plus button, choose the exact copy of `pupu键盘侠.app` you run, and turn it on. Choose **Quit & Reopen** if prompted.
4. If pupu is still closed, open the copy you just authorized. Try typing in a regular text field in another app.

Alternatively, run `/usr/bin/tccutil reset ListenEvent local.pupu.keyboarddog` in Terminal to reset only pupu’s Input Monitoring permission. Reopen the app and grant access again.

### Where did pupu go? Why can’t I drag it?

Choose **重置位置** (Reset Position) from the paw menu to bring pupu back on screen. If you can’t drag the puppy, turn off **鼠标穿透** (Click Through).

<a id="keyboard"></a>

## Keyboard input and source code

**Keyboard interaction reference** — [ayangweb/BongoCat](https://github.com/ayangweb/BongoCat) · [v2.4.1 (47a73ed)](https://github.com/ayangweb/BongoCat/commit/47a73ed1765b13fdd674ec356d51b5b16a6b5a5b)

BongoCat inspired the floating window and the way the pet responds to keystrokes. The table below follows pupu’s own Swift implementation using AppKit and Core Graphics. BongoCat is not a build dependency.

Choose **试敲按键…** (Test Keys) from the paw menu. Press A and P to test the left and right paws, then switch to another app to test system-wide input. Both paths feed the same animation code.

| Stage | Source | What happens |
| --- | --- | --- |
| Typing in the test window | [App.swift](Sources/App.swift#L56-L66) | `NSEvent.addLocalMonitorForEvents` receives key events in pupu and returns them unchanged. |
| Typing in other apps | [KeyboardMonitor.swift](Sources/KeyboardMonitor.swift#L17-L59) | `CGPreflightListenEventAccess()` checks permission before the app creates a `.listenOnly` event tap for `keyDown`. It filters out events handled locally. |
| Combining both paths | [App.swift](Sources/App.swift#L342-L345) | Both paths pass the physical key code and repeat flag to `animatePress`. The animation needs no text from the input method. |
| Picking a key and paw | [PetKeyboard.swift](Sources/PetKeyboard.swift) | Each binding maps to a keycap rectangle and a paw assignment. Q and 1 share a position on the miniature keyboard, as do P and 0. |
| Starting the animation | `press` in [PetView.swift](Sources/PetView.swift) | The chosen paw moves, the ears react, and the blush updates. The space bar uses whichever paw struck last. |

If the test window works but other apps don’t, check Input Monitoring first. If only one key lands in the wrong place, check its binding in `PetKeyboard` and the contact point in `Key.contact(for:)`.

<a id="motion"></a>

## Animating a single PNG

**How far can a puppy reach with just one transparent PNG?** Watch pupu lift a paw, lean across the keyboard, and tap a key as its ears bounce. Every pose starts with the same drawing. Your keystrokes set the destination, and Swift and Core Graphics calculate and draw the frames in between.

Open the [original drawing](assets/小狗形象预览-扁平手绘-v2.png). Both paws rest against pupu’s belly. There’s no keyboard in the image and no second pose. The single PNG supplies the character. Code draws the keyboard and blush, while the headphones, notes, and reminder icon have their own assets.

The tricky moment comes when a paw lifts. Move a cutout of the left paw forward and the original paw is still there. Erase it and you leave a hole in the belly. To solve both problems, pupu prepares several versions of the body when it loads the drawing.

```mermaid
flowchart TD
    A["Original PNG"] --> B["Separate ears by color"]
    A --> C["Cut out both paws"]
    B --> D["Body without ears"]
    C --> E["Fill the areas behind the paws"]
    D --> F["Cache three body variants"]
    E --> F
    B --> G["Pivot ears at their roots"]
    C --> H["Stretch forearms, preserve paws"]
    F --> I["Choose a body for this pose"]
    G --> J["Draw the frame"]
    I --> J
    H --> J
```

### Preparing the layers

- **Ears.** [EarArtwork.swift](Sources/EarArtwork.swift) looks for brown pixels inside two rectangles. It copies those pixels to separate ear layers and clears them from the body. The pale cheeks stay in place when the ears swing.
- **Paws.** In [PawArtwork.swift](Sources/PawArtwork.swift), `outline(mirrored:)` traces the left paw with Bézier curves and mirrors the path for the right paw. A gradient softens the seam at each shoulder.
- **Body.** `makeUndercoat` samples nearby texture and uses the jawline and edge gradients to fill the area hidden by each paw. [PetView.swift](Sources/PetView.swift) caches three versions of the body with the left paw, right paw, or both paws removed. It chooses the one that matches the current reach.

### From a keypress to a moving paw

Try pressing A and then G before the left paw returns. [PawMotion.swift](Sources/PawMotion.swift) calls `pose(at: now)` to find the paw’s current position. The paw can change course in midair and head straight for G.

1. **Lift and reach.** The trip takes about 46–88 milliseconds, depending on the distance to the key. A longer horizontal reach gives the paw a higher arc. This is the calculation in `arc`, written out for clarity. The y-axis points down, so lifting the paw means subtracting from y.

   ```swift
   let t = smooth(progress)
   let x = from.x + (to.x - from.x) * t
   let y = from.y + (to.y - from.y) * t - 4 * t * (1 - t) * lift
   ```

   The extra height is zero at either end and exactly `lift` at the midpoint. That lets the paw clear the keycaps before landing.

2. **Press and return.** The same `pressure` value drives the paw and keycap downward together. Unless another strike interrupts it, the paw starts returning 250 ms after the keypress and takes 180 ms to settle.
3. **Preserve the paw shape.** `PawArtwork.extended(to:)` stretches the pixels between shoulder and wrist. It copies the rounded paw below the wrist row by row, preserving its shape and brushwork even on a long reach.
4. **Follow through.** `bodyMovement` uses both paws’ displacements to shift and tilt the body. [EarMotion.swift](Sources/EarMotion.swift) uses springs to swing and bend the ears. [CheekHeat.swift](Sources/CheekHeat.swift) builds up blush with typing speed and ignores automatic repeats from held keys.

[PetView.render](Sources/PetView.swift) draws the notes and ears first, then the body, blush, and headphones, followed by the keyboard and paws. When paws overlap, the one that struck most recently appears on top. The animation timer targets 60 updates per second and stops once all motion settles.

<a id="customize"></a>

## Draw your own pet

### Keep pupu’s pose and silhouette

Use the [original drawing](assets/小狗形象预览-扁平手绘-v2.png) as a low-opacity guide layer. Draw over it, lining up the ear roots, shoulders, wrists, and paw tips. For a first pass, try new markings, a different expression, or a sweater while keeping the brown ears. Hide the guide before exporting.

1. Export a **1254 × 1254 pixel transparent PNG**. Keep the transparent margins and disable automatic trimming. The loader checks the dimensions of both the character and headphone images.
2. Replace `assets/小狗形象预览-扁平手绘-v2.png`. To keep the original, save your drawing as `assets/my-pet.png`, set `source_image="$assets/my-pet.png"` in [build.sh](build.sh), and append `!/assets/my-pet.png` to [.gitignore](.gitignore). Update the image paths in both READMEs if you want them to show your pet.
3. Quit the running app and run `bash build.sh && open "./pupu键盘侠.app"` from the repository root. The script packages your image as `dog.png` and regenerates the app icon. Use **试敲按键…** (Test Keys) to preview each revision without needing system-wide input access.

### Change ear color, proportions, or pose

The layer extraction code uses coordinates and colors specific to the original drawing. You’ll need to place the joints yourself for a new silhouette. All coordinates below are in source pixels, measured from the top-left corner, with x increasing to the right and y increasing downward.

| Symptom | Where to adjust | Original settings |
| --- | --- | --- |
| Ears stay still or carry part of the face with them | `leftBounds`, `rightBounds`, and `separateEar` in [EarArtwork.swift](Sources/EarArtwork.swift) | Left rectangle at (72, 260), size 182 × 382. Right rectangle at (978, 260), size 185 × 382. Adjust the brown pixel filter for gray or white ears. If the ears and face share a color, try a path mask. |
| Ears pivot in the wrong place | `root` in [EarArtwork.swift](Sources/EarArtwork.swift) | Left (228, 272), right (995, 272). |
| Lifting a paw leaves a ghost or gap | `leftBounds`, `outline`, and `makeUndercoat` in [PawArtwork.swift](Sources/PawArtwork.swift) | Left rectangle at (164, 824), size 270 × 250. The right paw mirrors across x = 603. For asymmetric paws, trace separate paths and adjust the fill regions. |
| Shoulders show seams or paw tips stretch | `shoulder`, `shoulderY`, `wristY`, and `restingTip` in the same file | Shoulder y = 844, wrist y = 942. Resting tips at (251, 1025) and (955, 1025). |
| Blush or headphones drift off the face | `drawBlush` and `render` in [PetView.swift](Sources/PetView.swift) | Blush centers at (326, 712) and (890, 712). The headphone overlay uses the same canvas size and draws 14 pixels lower. |

Keep each sampling rectangle inside the canvas. The ear and paw routines read pixels directly. If the new paws rest at a different height, adjust the keyboard layout in [PetKeyboard.swift](Sources/PetKeyboard.swift) too.

**Test the new drawing.** Check the shoulders at rest. Alternate A and G quickly to test a midair turn, then A and P to check the fill behind both paws. Play some audio to check the headphones. The deadline panel draws its own dog face in [DogCompletionButton.swift](Sources/DogCompletionButton.swift), so swapping the PNG leaves that button unchanged.

## Source guide

| Topic | Start here |
| --- | --- |
| Windows, menus, and app coordination | [App.swift](Sources/App.swift) |
| Physical keys and virtual keycaps | [KeyboardMonitor.swift](Sources/KeyboardMonitor.swift), [PetKeyboard.swift](Sources/PetKeyboard.swift) |
| Compositing and motion | [PetView.swift](Sources/PetView.swift), [PawMotion.swift](Sources/PawMotion.swift), [EarMotion.swift](Sources/EarMotion.swift) |
| Audio detection and animation | [SystemAudioPlaybackMonitor.swift](Sources/SystemAudioPlaybackMonitor.swift), [MusicPlaybackMonitor.swift](Sources/MusicPlaybackMonitor.swift), [MusicMotion.swift](Sources/MusicMotion.swift) |
| Calendar data, reminders, and completion marks | [CalendarReminders.swift](Sources/CalendarReminders.swift), [PetCalendarBadge.swift](Sources/PetCalendarBadge.swift), [DogCompletionButton.swift](Sources/DogCompletionButton.swift) |
| Asset processing, compilation, and local signing | [build.sh](build.sh), [Info.plist](Info.plist) |
