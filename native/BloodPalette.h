#import <Cocoa/Cocoa.h>

// Keep Blood's flat surfaces separate from the derived colors of imported themes.
static inline BOOL FLIsBlood(NSColor *primary) {
    return [primary isEqual:[NSColor colorWithSRGBRed:220/255.0 green:31/255.0 blue:58/255.0 alpha:1]];
}

static inline NSColor *FLNeutral(unsigned byte) {
    CGFloat channel = byte / 255.0;
    return [NSColor colorWithSRGBRed:channel green:channel blue:channel alpha:1];
}

static inline NSColor *FLBloodSurface(void) { return FLNeutral(0x0A); }
static inline NSColor *FLBloodContainer(void) { return FLNeutral(0x14); }
static inline NSColor *FLBloodOutline(void) { return FLNeutral(0x26); }
static inline NSColor *FLBloodOnSurface(void) { return FLNeutral(0x8A); }

static inline void FLBloodBorder(NSView *view) {
    view.layer.borderWidth = 1;
    view.layer.borderColor = FLBloodOutline().CGColor;
}
