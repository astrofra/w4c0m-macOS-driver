# App icon

`AppIcon.png` is the square master for W4c0m's app icon, prepared from the
character drawing supplied by Astrofra. The complete head remains visible.

`scripts/build-icon.sh` uses macOS `sips` and `iconutil` to produce all ten
standard and Retina icon representations, from 16 to 1024 pixels. The result
is `.build/native/W4c0m.icns`, copied into the app bundle during the build.
Rebuilding the icon does not require an image-generation service.

## Image preparation

Tool: built-in imagegen, edit mode, one attached input image, opaque background.
Output master: 1254 × 1254 pixels.

Prompt used:

> Use case: identity-preserve. Asset type: square macOS application icon master.
> Image 1 is the edit target, the user's original black ink drawing on white
> paper. Perform a faithful CROP ONLY around the central character's entire
> head. Include the whole head from the very top of the long swept black
> hair/hat shape to the lowest chin, and keep the black hair mass on the left
> of the face inside the crop, with a small white-paper margin. The face is
> in the upper middle of the original, not the gun at left or the hand at
> right. Frame roughly the original region x=1100..2170, y=20..1120, adjusting
> only as necessary to fit the complete head into a square. Keep the existing
> face, angular shapes, expression, eyes, nose, mouth, black ink texture,
> paper background and every visible line exactly as in the original; no
> reinterpretation, no redrawing, no smoothing or vectorization, no new
> details, no text, no border, no icon mockup. Exclude the torso and gun by
> framing. Output a square raster image suitable for an app icon, opaque
> white/paper background.
