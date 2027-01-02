#import <Foundation/Foundation.h>

NSString *FLInlineCommand(NSString *op, NSString *token, NSString *value);

// Main thread only. Pass a fixed diagnostic code, never editor or provider data.
void FLInlineLog(NSString *code);
