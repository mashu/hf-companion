import Toybox.Lang;
import Toybox.Graphics;
import Toybox.Math;

// Programmatic gradient and pill primitives. Everything is drawn with basic
// dc calls (no bitmaps), so it stays crisp at any size, uses no persistent
// memory, and only runs on the rare data-change redraw.
module Gfx {

    // Linear interpolate between two 0xRRGGBB colours; t is clamped to 0..1.
    function lerp(c1 as Number, c2 as Number, t as Float) as Number {
        if (t < 0.0) { t = 0.0; }
        if (t > 1.0) { t = 1.0; }
        var r1 = (c1 >> 16) & 0xFF; var g1 = (c1 >> 8) & 0xFF; var b1 = c1 & 0xFF;
        var r2 = (c2 >> 16) & 0xFF; var g2 = (c2 >> 8) & 0xFF; var b2 = c2 & 0xFF;
        var r = (r1 + (r2 - r1) * t).toNumber();
        var g = (g1 + (g2 - g1) * t).toNumber();
        var b = (b1 + (b2 - b1) * t).toNumber();
        return (r << 16) | (g << 8) | b;
    }

    // Vertical gradient fill, drawn as horizontal bands `step` px tall.
    function vGradient(dc as Graphics.Dc, x as Number, y as Number,
                       w as Number, h as Number,
                       cTop as Number, cBottom as Number, step as Number) as Void {
        if (h <= 0 || step <= 0) { return; }
        var yy = y;
        while (yy < y + h) {
            var t = (yy - y).toFloat() / h;
            dc.setColor(lerp(cTop, cBottom, t), Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x, yy, w, step);
            yy += step;
        }
    }

    // Rounded pill (stadium) filled with a vertical gradient. Rounded ends are
    // produced by insetting each scanline along a circular profile, so corners
    // stay smooth without needing bitmaps or alpha.
    function gradientPill(dc as Graphics.Dc, x as Number, y as Number,
                          w as Number, h as Number,
                          cTop as Number, cBottom as Number, r as Number) as Void {
        if (w <= 0 || h <= 0) { return; }
        if (r > h / 2) { r = h / 2; }
        if (r > w / 2) { r = w / 2; }
        var rf = r.toFloat();
        var span = (h > 1) ? (h - 1) : 1;
        for (var i = 0; i < h; i += 1) {
            var inset = 0;
            if (i < r) {
                var dy = rf - i - 0.5;
                inset = (rf - Math.sqrt(rf * rf - dy * dy)).toNumber();
            } else if (i >= h - r) {
                var dy2 = i - (h - r) + 0.5;
                inset = (rf - Math.sqrt(rf * rf - dy2 * dy2)).toNumber();
            }
            if (inset < 0) { inset = 0; }
            var lineW = w - 2 * inset;
            if (lineW <= 0) { continue; }
            var t = i.toFloat() / span;
            dc.setColor(lerp(cTop, cBottom, t), Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x + inset, y + i, lineW, 1);
        }
    }

    // Flat stadium for 64-colour MIP. Gradients band on ARGB2222; a single
    // palette colour stays crisp in sunlight.
    function solidPill(dc as Graphics.Dc, x as Number, y as Number,
                       w as Number, h as Number,
                       color as Number, r as Number) as Void {
        if (r > h / 2) { r = h / 2; }
        if (r > w / 2) { r = w / 2; }
        if (r < 1) { r = 1; }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (dc has :fillRoundedRectangle) {
            dc.fillRoundedRectangle(x, y, w, h, r);
        } else {
            dc.fillRectangle(x, y, w, h);
        }
    }
}
