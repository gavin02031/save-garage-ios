#import "PythonRuntime.h"
#include <Python/Python.h>

static BOOL gStarted = NO;

static NSString *SGFormatPythonError(void) {
    PyObject *type = NULL, *value = NULL, *traceback = NULL;
    PyErr_Fetch(&type, &value, &traceback);
    PyErr_NormalizeException(&type, &value, &traceback);
    NSString *message = @"Python error";
    if (value) {
        PyObject *str = PyObject_Str(value);
        if (str) {
            const char *utf8 = PyUnicode_AsUTF8(str);
            if (utf8) message = [NSString stringWithUTF8String:utf8];
            Py_DECREF(str);
        }
    }
    Py_XDECREF(type);
    Py_XDECREF(value);
    Py_XDECREF(traceback);
    return message;
}

NSString *SGPythonStart(NSString *pythonHome, NSString *appPath, NSString *packagesPath) {
    if (gStarted) return nil;

    setenv("LANG", "en_US.UTF-8", 1);
    setenv("LC_ALL", "en_US.UTF-8", 1);
    setenv("PYTHONHOME", pythonHome.UTF8String, 1);
    setenv("PYTHONDONTWRITEBYTECODE", "1", 1);
    NSString *certPath = [appPath stringByAppendingPathComponent:@"cacert.pem"];
    if ([[NSFileManager defaultManager] fileExistsAtPath:certPath]) {
        setenv("SSL_CERT_FILE", certPath.UTF8String, 1);
        setenv("REQUESTS_CA_BUNDLE", certPath.UTF8String, 1);
    }

    PyPreConfig preconfig;
    PyConfig config;
    PyPreConfig_InitIsolatedConfig(&preconfig);
    PyConfig_InitIsolatedConfig(&config);
    preconfig.utf8_mode = 1;
    preconfig.configure_locale = 1;
    config.buffered_stdio = 0;
    config.write_bytecode = 0;
    config.install_signal_handlers = 1;
    config.module_search_paths_set = 1;
    config.site_import = 1;

    PyStatus status = Py_PreInitialize(&preconfig);
    if (PyStatus_Exception(status)) {
        PyConfig_Clear(&config);
        return [NSString stringWithFormat:@"Python pre-init failed: %s", status.err_msg];
    }

    wchar_t *whome = Py_DecodeLocale(pythonHome.UTF8String, NULL);
    status = PyConfig_SetString(&config, &config.home, whome);
    PyMem_RawFree(whome);
    if (PyStatus_Exception(status)) {
        PyConfig_Clear(&config);
        return [NSString stringWithFormat:@"Python home failed: %s", status.err_msg];
    }

    status = PyConfig_Read(&config);
    if (PyStatus_Exception(status)) {
        PyConfig_Clear(&config);
        return [NSString stringWithFormat:@"Python config failed: %s", status.err_msg];
    }

    NSString *stdlib = [pythonHome stringByAppendingPathComponent:@"lib/python3.13"];
    NSString *dynload = [stdlib stringByAppendingPathComponent:@"lib-dynload"];
    for (NSString *path in @[stdlib, dynload, appPath, packagesPath]) {
        wchar_t *w = Py_DecodeLocale(path.UTF8String, NULL);
        status = PyWideStringList_Append(&config.module_search_paths, w);
        PyMem_RawFree(w);
        if (PyStatus_Exception(status)) {
            PyConfig_Clear(&config);
            return [NSString stringWithFormat:@"Python path failed: %s", status.err_msg];
        }
    }

    status = Py_InitializeFromConfig(&config);
    PyConfig_Clear(&config);
    if (PyStatus_Exception(status)) {
        return [NSString stringWithFormat:@"Python init failed: %s", status.err_msg];
    }

    PyObject *site = PyImport_ImportModule("site");
    if (site) {
        PyObject *addsitedir = PyObject_GetAttrString(site, "addsitedir");
        if (addsitedir && PyCallable_Check(addsitedir)) {
            PyObject *arg = PyUnicode_FromString(packagesPath.UTF8String);
            PyObject *result = PyObject_CallFunctionObjArgs(addsitedir, arg, NULL);
            Py_XDECREF(result);
            Py_XDECREF(arg);
        }
        Py_XDECREF(addsitedir);
        Py_DECREF(site);
    }
    PyErr_Clear();

    gStarted = YES;
    PyEval_SaveThread();
    return nil;
}

NSString *SGPythonRun(NSString *source) {
    if (!gStarted) return @"Python is not started";
    PyGILState_STATE gil = PyGILState_Ensure();
    int rc = PyRun_SimpleString(source.UTF8String);
    NSString *error = nil;
    if (rc != 0) error = SGFormatPythonError();
    PyGILState_Release(gil);
    return error;
}

BOOL SGPythonIsRunning(void) {
    return gStarted;
}
