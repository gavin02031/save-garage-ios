#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Starts the embedded CPython interpreter once. Returns nil on success, otherwise an error string.
NSString * _Nullable SGPythonStart(NSString *pythonHome, NSString *appPath, NSString *packagesPath);

/// Runs Python source in the already-started interpreter. Returns nil on success.
NSString * _Nullable SGPythonRun(NSString *source);

BOOL SGPythonIsRunning(void);

NS_ASSUME_NONNULL_END
