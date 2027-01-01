#include <stdio.h>
#include <dlfcn.h>
int main(void) {
    void *h = dlopen("libEGL_impl.so", RTLD_NOW | RTLD_GLOBAL);
    if (!h) { printf("dlopen fail: %s\n", dlerror()); return 1; }
    void *(*getDisplay)(void*) = (void*(*)(void*))dlsym(h, "eglGetDisplay");
    int (*init)(void*, int*, int*) = (int(*)(void*,int*,int*))dlsym(h, "eglInitialize");
    int (*getError)(void) = (int(*)(void))dlsym(h, "eglGetError");
    const char *(*query)(void*, int) = (const char*(*)(void*,int))dlsym(h, "eglQueryString");
    printf("sym getDisplay=%p init=%p\n", (void*)getDisplay, (void*)init);
    void *dpy = getDisplay((void*)0);
    printf("dpy=%p\n", dpy);
    int maj = 0, min = 0;
    int ok = init(dpy, &maj, &min);
    printf("eglInitialize ok=%d maj=%d min=%d err=0x%x\n", ok, maj, min, getError ? getError() : -1);
    if (query && dpy) printf("vendor=%s version=%s\n", query(dpy, 0x3053), query(dpy, 0x3054));
    return 0;
}
