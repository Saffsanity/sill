**The words under a window's three lights stay whole (2026-12-31, branch `window-lights-japanese` from main at 6861903).**
In Japanese フルスクリーン broke mid-word, and in Spanish "Salir de pantalla completa" was cut to "pantalla c…".
The words may now reach 6 pt past their 60 pt slot each side (the card and circles keep their size) and shrink to 80 %.
Checked: mock Mac in the simulator at 402×874, all nine languages, normal, full-screen and minimized windows.
Not checked: a real device, smaller screens, or the Duo's crease (it draws the same `WindowLights`, read in the code).
