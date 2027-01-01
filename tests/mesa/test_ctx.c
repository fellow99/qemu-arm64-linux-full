#include <stdio.h>
#include <dlfcn.h>
#include <string.h>
typedef void* EGLDisplay; typedef void* EGLConfig; typedef void* EGLContext; typedef void* EGLSurface; typedef int EGLint; typedef unsigned EGLBoolean;
int main(void) {
    void *h = dlopen("libEGL_impl.so", RTLD_NOW | RTLD_GLOBAL);
    void *(*getDisplay)(void*) = dlsym(h, "eglGetDisplay");
    int (*init)(void*, int*, int*) = dlsym(h, "eglInitialize");
    int (*getError)(void) = dlsym(h, "eglGetError");
    const char *(*query)(void*, int) = dlsym(h, "eglQueryString");
    EGLBoolean (*choose)(void*, EGLint*, EGLConfig*, EGLint, EGLint*) = dlsym(h, "eglChooseConfig");
    EGLBoolean (*bind)(void*, int) = dlsym(h, "eglBindAPI");
    EGLContext (*createCtx)(void*, EGLConfig, EGLContext, const EGLint*) = dlsym(h, "eglCreateContext");
    EGLSurface (*createPbuf)(void*, EGLConfig, const EGLint*) = dlsym(h, "eglCreatePbufferSurface");
    EGLBoolean (*makeCurrent)(EGLDisplay, EGLSurface, EGLSurface, EGLContext) = dlsym(h, "eglMakeCurrent");
    EGLBoolean (*destroyCtx)(EGLDisplay, EGLContext) = dlsym(h, "eglDestroyContext");
    EGLDisplay dpy = getDisplay(0); int maj=0,min=0; init(dpy,&maj,&min);
    printf("EGL %d.%d vendor=%s ver=%s clientapis=%s err=0x%x\n", maj, min,
        query(dpy,0x3053), query(dpy,0x3054), query(dpy,0x308D), getError());
    EGLint cfgAttrs[] = {0x3033 /*SURFACE_TYPE*/, 0x0001 /*PBUFFER_BIT*/ | 0x0004 /*WINDOW_BIT*/, 0x3040 /*RENDERABLE_TYPE*/, 0, 0x3038};
    EGLConfig cfg; EGLint n=0;
    choose(dpy, NULL, &cfg, 1, &n);
    printf("choose any n=%d err=0x%x\n", n, getError());
    if (n>0) {
        EGLint r; int (*getCfgAttrib)(void*, EGLConfig, EGLint, EGLint*) = dlsym(h, "eglGetConfigAttrib");
        getCfgAttrib(dpy,cfg,0x3040,&r); printf("renderable=0x%x\n", r);
    }
    bind(dpy, 0x30A0 /*OPENGL_ES_API*/);
    EGLint attrs3[] = {0x3098 /*CLIENT_VERSION*/, 3, 0x3038};
    EGLContext c = createCtx(dpy, cfg, NULL, attrs3);
    printf("ctx client3=%p err=0x%x\n", c, getError());
    if (c) destroyCtx(dpy, c);
    EGLint attrs3b[] = {0x3098, 2, 0x3038};
    c = createCtx(dpy, cfg, NULL, attrs3b);
    printf("ctx client2=%p err=0x%x\n", c, getError());
    if (c) destroyCtx(dpy, c);
    EGLint attrsmaj[] = {0x3098, 3, 0x30FB /*MAJOR*/, 3, 0x30FC /*MINOR*/, 0, 0x3038};
    c = createCtx(dpy, cfg, NULL, attrsmaj);
    printf("ctx both3=%p err=0x%x\n", c, getError());
    if (c) destroyCtx(dpy, c);
    return 0;
}
