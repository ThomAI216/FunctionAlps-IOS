# Third-party notices — FunctionAlps iOS

## Brand marks on the Devices screen (`FunctionAlps/Sources/Resources/Assets.xcassets/vendor-*.imageset`)
The monochrome marks identify the wearable services a member can link. The trademarks and logos belong to their
owners (Ōura Health Oy, WHOOP Inc., Polar Electro Oy, Suunto Oy, Garmin Ltd., Google LLC / Fitbit) and are used only
to identify those services; no endorsement is implied. The vector files come from:
- **Simple Icons** (https://simpleicons.org) — `vendor-garmin`, `vendor-google` (the Fitbit mark). Licence: CC0 1.0.
- **Arcticons** (https://arcticons.com) — `vendor-oura`, `vendor-whoop`, `vendor-polar`, `vendor-suunto`.
  Licence: CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/); files modified: stroke colour and width.
Withings has no open-licence mark; the app draws its wordmark until the practice adds the official press-kit logo
(see `docs/DEPLOYMENT.md` → Vendor logos).

## Bristol Stool Form Scale (`FunctionAlps/Sources/Resources/Media/bristol-chart.jpg`)
The stool-type chart opened from the check-in's stool card is a crop of the Norgine "The Bristol Stool Form Scale"
chart (UK/COR/0118/0853, January 2018) the practice supplied on 2026-11-10: the seven-row table and its attribution,
which the crop keeps verbatim — "Distributed with the kind permission of Dr K. W. Heaton; formerly reader in
Medicine at the University of Bristol. Reproduced as a service to the medical profession by Norgine Ltd.
©2017 Norgine group of companies." The illustrations are © Norgine; the scale is Lewis & Heaton, 1997. The crop must
not be cut further so as to drop the attribution. Use in a commercial app beyond that service to the profession is
for the practice to confirm with Norgine.

## Anatomy renders (`FunctionAlps/Sources/Resources/Media/body_*.webp`)
The body images on the training and Home screens (a translucent body, front and back, and one layer per muscle group
that lights up when an exercise works it) are renders of the **Z-Anatomy** 3D models (https://www.z-anatomy.com,
models by Gauthier Kervyn and the Z-Anatomy project, distributed with the Z-Anatomy PC app by Lluís Vinent Juanico,
https://github.com/LluisV/Z-Anatomy), themselves derived from **BodyParts3D** (© The Database Center for Life Science,
CC BY-SA 2.1 JP). Licence: CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/). Changes: rendered with
Blender in FunctionAlps's own materials (frosted skin, shaded muscles), then each worked muscle recoloured in a solid
orange (paler when it only helps) with a dark outline (`FunctionAlps/Scripts/gen_body_layers.py`), cropped and compressed; muscles grouped into the app's 22 muscle keys. Under the licence, these rendered images (and only them)
may be reused by anyone under CC BY-SA 4.0 with this attribution.
