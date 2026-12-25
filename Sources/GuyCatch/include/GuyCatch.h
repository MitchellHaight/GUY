#import <Foundation/Foundation.h>
/// Runs the block. If Apple's audio code throws, returns the reason instead of ending the app: Swift can't catch these itself.
NSString *_Nullable GuyCatch(void (NS_NOESCAPE ^_Nonnull block)(void));
