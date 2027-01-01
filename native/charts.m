#import "segments.h"

// Day keys from SQLite already represent local calendar days. Use UTC only for
// arithmetic on those keys, so a DST transition cannot shorten or add a column.
static const NSInteger daySeconds = 86400;
static NSDate *dayDate(NSInteger day) {
    return [NSDate dateWithTimeIntervalSince1970:day * daySeconds];
}

static NSString *number(double value) {
    return [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
}

static NSString *shortNumber(double n) {
    if (n < 1000) return number(n);
    double scale = n >= 1e9 ? 1e9 : n >= 1e6 ? 1e6 : 1000;
    return [number(round(n / scale * 10) / 10) stringByAppendingString:scale == 1e9 ? @"B" : scale == 1e6 ? @"M" : @"K"];
}

static id decodeChart(NSString *value) {
    if (!value.length) return nil;
    return [NSJSONSerialization JSONObjectWithData:[value dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
}

@interface FLChartView : NSView <NSViewToolTipOwner>
@property NSColor *ink, *muted, *card, *primary;
@property NSArray<NSColor *> *palette;
@property NSArray<NSString *> *names;
@property NSArray<NSNumber *> *counts;
@property NSString *unit;
@property NSMutableArray<NSBezierPath *> *paths;
@property NSMutableArray<NSColor *> *colors;
@property NSMutableArray<NSString *> *hints;
@property NSMutableArray<NSValue *> *hintRects;
@property NSMutableDictionary<NSNumber *, NSString *> *slices;
@property NSRect donutRect;
@property NSUInteger hovered;
@property NSMutableDictionary<NSNumber *, NSDictionary *> *dates;
@property NSInteger today, first;
@property NSDateFormatter *formatter;
@property BOOL ja;
@end

@implementation FLChartView
- (BOOL)isFlipped { return YES; }

- (void)drawRect:(NSRect)dirtyRect {
    for (NSUInteger i = 0; i < self.paths.count; i++) {
        NSColor *color = self.colors[i];
        if (i == self.hovered) color = [color blendedColorWithFraction:0.23 ofColor:self.ink];
        [color setFill];
        [self.paths[i] fill];
    }
}

- (NSUInteger)shapeAt:(NSPoint)point {
    for (NSUInteger i = 0; i < self.paths.count; i++) {
        NSBezierPath *path = self.paths[i];
        if (NSPointInRect(point,path.bounds) && [path containsPoint:point]) return i;
    }
    return NSNotFound;
}

- (void)mouseMoved:(NSEvent *)event {
    NSUInteger index = [self shapeAt:[self convertPoint:event.locationInWindow fromView:nil]];
    if (index == self.hovered) return;
    self.hovered = index;
    self.needsDisplay = YES;
}
- (void)mouseEntered:(NSEvent *)event { [self mouseMoved:event]; }
- (void)mouseExited:(NSEvent *)event { self.hovered = NSNotFound; self.needsDisplay = YES; }

- (void)fill:(NSBezierPath *)path color:(NSColor *)color {
    [self.paths addObject:path];
    [self.colors addObject:color];
}

- (void)hint:(NSString *)text rect:(NSRect)rect {
    [self.hintRects addObject:[NSValue valueWithRect:rect]];
    [self.hints addObject:text];
}

- (NSString *)view:(NSView *)view stringForToolTip:(NSToolTipTag)tag point:(NSPoint)point userData:(void *)data {
    if (data) return self.hints[(NSUInteger)data-1];
    return self.slices[@([self shapeAt:point])] ?: @"";
}

- (void)label:(NSString *)value rect:(NSRect)rect font:(NSFont *)font color:(NSColor *)color align:(NSTextAlignment)alignment {
    NSTextField *label = [NSTextField labelWithString:value];
    label.font = font;
    label.textColor = color;
    label.alignment = alignment;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.frame = rect;
    [self addSubview:label];
}

- (void)readSeries:(NSDictionary *)series {
    self.ja = [series[@"ja"] boolValue];
    self.dates = [NSMutableDictionary dictionary];
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyy-MM-dd";
    NSString *today = [formatter stringFromDate:NSDate.date];
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    self.today = [formatter dateFromString:today].timeIntervalSince1970 / daySeconds;
    self.first = self.today;
    for (NSDictionary *row in series[@"dates"]) {
        NSDate *date = [formatter dateFromString:row[@"name"]];
        if (!date) continue;
        NSInteger day = date.timeIntervalSince1970 / daySeconds;
        self.dates[@(day)] = row;
        self.first = MIN(self.first, day);
    }
    NSInteger days = [series[@"days"] integerValue];
    if (days > 0) self.first = self.today - days + 1;
    formatter.locale = [NSLocale localeWithLocaleIdentifier:self.ja ? @"ja_JP" : @"en_US"];
    formatter.dateFormat = self.ja ? @"M月d日" : @"MMM d";
    self.formatter = formatter;
}

- (void)donut:(NSRect)rect {
    double total = [[self.counts valueForKeyPath:@"@sum.self"] doubleValue];
    if (total <= 0) return;
    self.donutRect = rect;
    self.slices = [NSMutableDictionary dictionary];
    NSPoint center = NSMakePoint(NSMidX(rect), NSMidY(rect));
    CGFloat radius = NSWidth(rect) / 2, inner = radius * 0.65;
    CGFloat angle = -90;
    for (NSUInteger i = 0; i < self.counts.count; i++) {
        CGFloat span = self.counts[i].doubleValue / total * 360;
        if (!span) continue;
        CGFloat gap = span == 360 ? 0 : MIN(0.75, span * 0.1);
        NSBezierPath *slice = [NSBezierPath bezierPath];
        [slice appendBezierPathWithArcWithCenter:center radius:radius startAngle:angle + gap endAngle:angle + span - gap];
        [slice appendBezierPathWithArcWithCenter:center radius:inner startAngle:angle + span - gap endAngle:angle + gap clockwise:YES];
        [slice closePath];
        self.slices[@(self.paths.count)] = [NSString stringWithFormat:@"%@ · %@ %@ · %.1f%%",self.names[i],
            number(self.counts[i].doubleValue),self.unit,span/3.6];
        [self fill:slice color:self.palette[i % self.palette.count]];
        angle += span;
    }
    [self label:shortNumber(total) rect:NSMakeRect(center.x-inner,center.y-22,inner*2,28)
           font:FLFont(21, NSFontWeightSemibold) color:self.ink align:NSTextAlignmentCenter];
    [self label:self.unit rect:NSMakeRect(center.x-inner,center.y+5,inner*2,19)
           font:FLFont(11, NSFontWeightRegular) color:self.muted align:NSTextAlignmentCenter];
}

- (void)legend:(NSRect)rect columns:(NSUInteger)columns {
    CGFloat column = floor(NSWidth(rect) / columns);
    double total = [[self.counts valueForKeyPath:@"@sum.self"] doubleValue];
    for (NSUInteger i = 0; i < self.names.count; i++) {
        CGFloat x = NSMinX(rect) + i % columns * column, y = NSMinY(rect) + i / columns * 26;
        [self fill:[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x,y+5,9,9)]
             color:self.palette[i % self.palette.count]];
        NSString *share = [NSString stringWithFormat:@"%.1f%%", 100 * self.counts[i].doubleValue / MAX(total,1)];
        [self label:self.names[i] rect:NSMakeRect(x+14,y,column-83,19) font:FLFont(12,NSFontWeightMedium)
              color:self.ink align:NSTextAlignmentLeft];
        [self label:share rect:NSMakeRect(x+column-68,y,54,19) font:FLFont(12,NSFontWeightRegular)
              color:self.muted align:NSTextAlignmentRight];
        [self hint:[NSString stringWithFormat:@"%@ · %@ %@ · %@",self.names[i],number(self.counts[i].doubleValue),self.unit,share]
              rect:NSMakeRect(x,y,column,22)];
    }
}

// Aggregate adjacent days when the selected range is wider than the plot.
// Empty dates occupy the same space as active ones, including at either end.
- (void)bars:(NSRect)rect stacked:(BOOL)stacked {
    CGFloat x = NSMinX(rect) + 47, width = NSWidth(rect) - 50, height = NSHeight(rect) - 35;
    NSInteger days = self.today - self.first + 1;
    NSInteger step = MAX(1,ceil(days / MAX(1,floor(width / 5))));
    NSInteger count = (days + step - 1) / step;
    CGFloat stride = width / count, bottom = NSMinY(rect)+height+8;
    NSMutableArray<NSMutableDictionary *> *bins = [NSMutableArray array];
    double peak = 0;
    for (NSInteger i=0; i<count; i++) [bins addObject:[NSMutableDictionary dictionary]];
    for (NSNumber *key in self.dates) {
        if (key.integerValue < self.first || key.integerValue > self.today) continue;
        NSMutableDictionary *bin = bins[(key.integerValue-self.first)/step];
        NSDictionary *row = self.dates[key];
        NSDictionary *values = stacked ? row[@"by_preset"] : @{self.unit:row[@"tokens"]};
        for (NSString *name in values) bin[name] = @([bin[name] doubleValue]+[values[name] doubleValue]);
        peak = MAX(peak, [[bin.allValues valueForKeyPath:@"@sum.self"] doubleValue]);
    }
    NSInteger intervals = peak < 4 ? MAX(1,peak) : 4;
    double scale = pow(10,MAX(0,floor(log10(MAX(1,peak)/intervals))-1));
    double top = intervals * scale * MAX(1,ceil(peak/(intervals*scale)));
    for (NSInteger j=0; j<=intervals; j++) {
        CGFloat y = round(bottom - height * j / intervals);
        [self fill:[NSBezierPath bezierPathWithRect:NSMakeRect(x,y,width,1)] color:[self.ink colorWithAlphaComponent:0.10]];
        [self label:shortNumber(top*j/intervals) rect:NSMakeRect(NSMinX(rect)-2,y-8,42,18)
               font:FLFont(11,NSFontWeightRegular) color:self.muted align:NSTextAlignmentRight];
    }
    NSArray *keys = stacked ? self.names : @[self.unit];
    NSInteger every = MAX(1,ceil(72/stride));
    for (NSInteger i=0; i<count; i++) {
        CGFloat center = x + stride*(i+0.5), w = MIN(42,floor(stride*0.76)), y = bottom;
        NSInteger start = self.first + i*step, end = MIN(self.today,start+step-1);
        NSString *date = [self.formatter stringFromDate:dayDate(start)];
        if (i % every == 0) {
            CGFloat left = MIN(NSMaxX(rect)-58,MAX(x-22,center-29));
            [self label:date rect:NSMakeRect(left,bottom+7,58,18) font:FLFont(11,NSFontWeightRegular)
                  color:self.muted align:NSTextAlignmentCenter];
        }
        NSMutableString *hint = [date mutableCopy];
        if (end > start) [hint appendFormat:@" – %@",[self.formatter stringFromDate:dayDate(end)]];
        for (NSUInteger j=0; j<keys.count; j++) {
            double amount = [bins[i][keys[j]] doubleValue];
            if (!amount) continue;
            CGFloat h = amount * height / top;
            y -= h;
            NSRect bar = NSMakeRect(round(center-w/2),y,w,h);
            CGFloat radius = MIN(2,h/4);
            [self fill:[NSBezierPath bezierPathWithRoundedRect:bar xRadius:radius yRadius:radius]
                 color:self.palette[j % self.palette.count]];
            [hint appendFormat:@"\n%@  %@",keys[j],number(amount)];
        }
        if (y < bottom) [self hint:hint rect:NSMakeRect(center-stride/2,bottom-height,stride,height)];
    }
}

- (CGFloat)calendar:(NSString *)mode {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    NSInteger first = [calendar dateByAddingUnit:NSCalendarUnitYear value:-1 toDate:dayDate(self.today)
                                       options:0].timeIntervalSince1970 / daySeconds + 1;
    NSInteger sunday = first - [calendar component:NSCalendarUnitWeekday fromDate:dayDate(first)] + 1;
    NSInteger weeks = (self.today-sunday)/7 + 1;
    CGFloat stride = NSWidth(self.bounds) / weeks, size = stride - 2;
    BOOL weekly = [mode isEqual:@"weekly"], cumulative = [mode isEqual:@"cumulative"];
    double running = 0, peak = 0;
    if (cumulative) {
        for (NSNumber *key in self.dates)
            if (key.integerValue < first) running += [self.dates[key][@"tokens"] doubleValue];
    }
    NSMutableArray<NSNumber *> *values = [NSMutableArray array];
    for (NSInteger day=first; day<=self.today; day++) {
        double amount = [self.dates[@(day)][@"tokens"] doubleValue];
        if (weekly) {
            NSInteger start = day - (day-sunday)%7;
            amount = 0;
            for (NSInteger i=start; i<start+7; i++) amount += [self.dates[@(i)][@"tokens"] doubleValue];
        }
        if (cumulative) { running += amount; amount = running; }
        peak = MAX(peak,amount);
        [values addObject:@(amount)];
    }
    NSDateFormatter *months = [self.formatter copy];
    months.dateFormat = self.ja ? @"M月" : @"MMM";
    CGFloat last = -40;
    for (NSInteger day=first; day<=self.today; day++) {
        NSInteger offset = day-sunday;
        CGFloat x = (offset/7)*stride, y = (offset%7)*stride;
        NSRect cell = NSMakeRect(x,y,size,size);
        double amount = values[day-first].doubleValue;
        NSColor *base = [self.card blendedColorWithFraction:0.08 ofColor:self.ink];
        NSColor *fill = amount > 0 ? [base blendedColorWithFraction:0.2+0.8*sqrt(amount/peak) ofColor:self.primary] : base;
        [self fill:[NSBezierPath bezierPathWithRoundedRect:cell xRadius:2 yRadius:2] color:fill];
        NSDate *date = dayDate(day);
        if ([calendar component:NSCalendarUnitDay fromDate:date] == 1 && x > last+34 && x+32 <= NSWidth(self.bounds)) {
            [self label:[months stringFromDate:date] rect:NSMakeRect(x-2,7*stride+3,36,17)
                   font:FLFont(11,NSFontWeightRegular) color:self.muted align:NSTextAlignmentLeft];
            last = x;
        }
        NSString *period = [self.formatter stringFromDate:date];
        if (weekly) {
            NSInteger start = day-offset%7;
            period = [NSString stringWithFormat:@"%@ – %@",[self.formatter stringFromDate:dayDate(start)],
                      [self.formatter stringFromDate:dayDate(start+6)]];
        }
        [self hint:[NSString stringWithFormat:@"%@ · %@ %@",period,number(amount),self.unit] rect:cell];
    }
    return ceil(7*stride)+22;
}
@end

NSView *FLChart(NSDictionary *spec, CGFloat width, NSColor *ink, NSColor *muted, NSColor *primary, NSColor *card) {
    FLChartView *view = [[FLChartView alloc] initWithFrame:NSMakeRect(0,0,width,0)];
    view.ink = ink;
    view.muted = muted;
    view.card = card;
    view.primary = primary;
    view.paths = [NSMutableArray array];
    view.colors = [NSMutableArray array];
    view.hints = [NSMutableArray array];
    view.hintRects = [NSMutableArray array];
    view.hovered = NSNotFound;
    view.unit = spec[@"text"];
    view.names = spec[@"options"];
    view.counts = decodeChart(spec[@"value"]);
    NSDictionary *series = decodeChart(spec[@"extra"]);
    if (series) [view readSeries:series];
    view.palette = @[primary, [primary blendedColorWithFraction:0.46 ofColor:ink],
        [NSColor colorWithSRGBRed:0.87 green:0.53 blue:0.26 alpha:1],
        [NSColor colorWithSRGBRed:0.55 green:0.43 blue:0.85 alpha:1],
        [NSColor colorWithSRGBRed:0.23 green:0.65 blue:0.66 alpha:1],
        [NSColor colorWithSRGBRed:0.32 green:0.52 blue:0.86 alpha:1],
        [NSColor colorWithSRGBRed:0.83 green:0.61 blue:0.20 alpha:1],
        [NSColor colorWithSRGBRed:0.41 green:0.63 blue:0.34 alpha:1]];
    NSString *kind = spec[@"id"];
    CGFloat height = 0;
    if ([kind isEqual:@"calendar"]) {
        height = [view calendar:series[@"mode"]];
    } else if ([kind isEqual:@"tokens"]) {
        height = 190;
        [view bars:NSMakeRect(0,0,width,height) stacked:NO];
    } else if (view.names.count && view.names.count == view.counts.count) {
        BOOL stacked = [kind isEqual:@"presets"] && view.dates.count;
        CGFloat diameter = stacked ? 174 : 152;
        CGFloat left = stacked ? 0 : 196;
        NSInteger columns = MAX(1, floor((width-left)/225));
        CGFloat legendHeight = ceil((double)view.names.count / columns) * 26;
        height = stacked ? 195 + legendHeight : MAX(diameter+8,legendHeight);
        CGFloat top = stacked ? 195 : floor((height-legendHeight)/2)+4;
        [view donut:NSMakeRect(10,stacked ? 4 : (height-diameter)/2,diameter,diameter)];
        if (stacked) [view bars:NSMakeRect(204,2,width-204,180) stacked:YES];
        [view legend:NSMakeRect(left,top,width-left,legendHeight) columns:columns];
    }
    [view setFrameSize:NSMakeSize(width,height)];
    [view addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingInVisibleRect | NSTrackingMouseEnteredAndExited | NSTrackingMouseMoved | NSTrackingActiveInKeyWindow
        owner:view userInfo:nil]];
    if (!NSIsEmptyRect(view.donutRect)) [view addToolTipRect:view.donutRect owner:view userData:NULL];
    for (NSUInteger i=0; i<view.hintRects.count; i++)
        [view addToolTipRect:view.hintRects[i].rectValue owner:view userData:(void *)(i+1)];
    view.accessibilityElement = YES;
    view.accessibilityRole = NSAccessibilityGroupRole;
    view.accessibilityLabel = view.unit;
    view.accessibilityValue = [view.hints componentsJoinedByString:@"\n"];
    return view;
}
