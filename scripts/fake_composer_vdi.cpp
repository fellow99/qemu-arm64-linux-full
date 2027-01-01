#include "v1_0/display_composer_type.h"
#include "v1_1/display_composer_type.h"
#include "v1_4/display_composer_type.h"
#include "display_common.h"
#include "buffer_handle.h"
#include <vector>
#include <string>
#include <linux/fb.h>
#include <errno.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <stdint.h>
#include <stdio.h>
#include <stdarg.h>
#include <algorithm>
#include <map>
#include <mutex>
#include <thread>
#include <chrono>

using namespace OHOS::HDI::Display;
using namespace OHOS::HDI::Display::Composer;
using namespace OHOS::HDI::Display::Composer::V1_0;

namespace {
void FakeLog(const char *fmt, ...)
{
    int fd = open("/data/log/sanitizer/fake_vdi.log", O_WRONLY | O_CREAT | O_APPEND, 0666);
    if (fd < 0) {
        return;
    }
    char buf[512];
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    if (n > 0) {
        (void)write(fd, buf, static_cast<size_t>(n > static_cast<int>(sizeof(buf)) ? sizeof(buf) : n));
    }
    close(fd);
}

struct Buf {
    int fd = -1;
    int w = 0;
    int h = 0;
    int stride = 0;
    int format = 0;
    int size = 0;
};

Buf FromHandle(const BufferHandle &b)
{
    Buf out;
    out.fd = (b.fd >= 0) ? dup(b.fd) : -1;
    out.w = b.width;
    out.h = b.height;
    out.stride = b.stride;
    out.format = b.format;
    out.size = b.size;
    return out;
}

void CloseBuf(Buf &b)
{
    if (b.fd >= 0) {
        close(b.fd);
        b.fd = -1;
    }
}

struct LayerState {
    Buf buffer;
    uint32_t zorder = 0;
    IRect rect = {0, 0, 0, 0};
    CompositionType comp = COMPOSITION_CLIENT;
};

std::mutex g_mutex;
std::map<uint32_t, LayerState> g_layers;
Buf g_client;
uint32_t g_nextLayer = 1;
uint32_t g_modeId = 0;

HotPlugCallback g_hotplugCb = nullptr;
void *g_hotplugData = nullptr;
VBlankCallback g_vblankCb = nullptr;
void *g_vblankData = nullptr;
RefreshCallback g_refreshCb = nullptr;
void *g_refreshData = nullptr;
bool g_vsyncEnabled = false;
unsigned int g_vblankSeq = 0;
int g_fbFd = -1;
void *g_fbMap = nullptr;
int g_fbSize = 0;
int g_fbWidth = 0;
int g_fbHeight = 0;
int g_fbStride = 0;

void VBlankThread()
{
    while (true) {
        std::this_thread::sleep_for(std::chrono::milliseconds(16));
        VBlankCallback cb = nullptr;
        void *data = nullptr;
        RefreshCallback rcb = nullptr;
        void *rdata = nullptr;
        bool enabled = false;
        {
            std::lock_guard<std::mutex> lk(g_mutex);
            enabled = g_vsyncEnabled;
            cb = g_vblankCb;
            data = g_vblankData;
            rcb = g_refreshCb;
            rdata = g_refreshData;
        }
        if (!enabled) {
            continue;
        }
        uint64_t ns = static_cast<uint64_t>(std::chrono::duration_cast<std::chrono::nanoseconds>(
            std::chrono::steady_clock::now().time_since_epoch()).count());
        if (cb != nullptr) {
            cb(g_vblankSeq++, ns, data);
        }
        if (rcb != nullptr) {
            rcb(0, rdata);
        }
    }
}

void EnsureThread()
{
    static bool started = false;
    if (!started) {
        started = true;
        std::thread(VBlankThread).detach();
    }
}

void EnsureFb()
{
    if (g_fbFd >= 0) {
        return;
    }
    g_fbFd = open("/dev/fb0", O_RDWR);
    if (g_fbFd < 0) {
        g_fbFd = open("/dev/graphics/fb0", O_RDWR);
    }
    if (g_fbFd < 0) {
        return;
    }
    fb_var_screeninfo vinfo;
    fb_fix_screeninfo finfo;
    memset(&vinfo, 0, sizeof(vinfo));
    memset(&finfo, 0, sizeof(finfo));
    if (ioctl(g_fbFd, FBIOGET_VSCREENINFO, &vinfo) != 0 ||
        ioctl(g_fbFd, FBIOGET_FSCREENINFO, &finfo) != 0) {
        return;
    }
    g_fbWidth = vinfo.xres;
    g_fbHeight = vinfo.yres;
    g_fbStride = finfo.line_length;
    g_fbSize = finfo.smem_len;
    g_fbMap = mmap(nullptr, g_fbSize, PROT_READ | PROT_WRITE, MAP_SHARED, g_fbFd, 0);
    if (g_fbMap == MAP_FAILED) {
        g_fbMap = nullptr;
    }
}

void PresentLocked()
{
    static int presentCount = 0;
    bool logThis = (presentCount++ < 20);
    EnsureFb();
    if (g_fbMap == nullptr || g_fbStride <= 0) {
        if (logThis) FakeLog("present no-fb fbFd=%d map=%p fbW=%d fbdH=%d stride=%d\n", g_fbFd, g_fbMap, g_fbWidth, g_fbHeight, g_fbStride);
        return;
    }
    uint8_t *dst = static_cast<uint8_t *>(g_fbMap);
    for (int y = 0; y < g_fbHeight; y++) {
        memset(dst + static_cast<size_t>(y) * g_fbStride, 0, static_cast<size_t>(g_fbWidth) * 4);
    }
    auto copyBuf = [&](const Buf &src, int dstX, int dstY, bool blend) {
        if (src.fd < 0 || src.w <= 0 || src.h <= 0) {
            return;
        }
        size_t mapLen = static_cast<size_t>(src.stride > 0 ? src.stride : src.w * 4) * static_cast<size_t>(src.h);
        void *srcMap = mmap(nullptr, mapLen, PROT_READ, MAP_SHARED, src.fd, 0);
        if (srcMap == MAP_FAILED) {
            if (logThis) FakeLog("present mmap-fail fd=%d w=%d h=%d stride=%d fmt=%d len=%zu erno=%d\n",
                src.fd, src.w, src.h, src.stride, src.format, mapLen, errno);
            return;
        }
        const uint8_t *sp = static_cast<const uint8_t *>(srcMap);
        int srcStride = src.stride > 0 ? src.stride : src.w * 4;
        bool swapRB = (src.format == PIXEL_FMT_RGBA_8888 || src.format == PIXEL_FMT_RGBX_8888);
        bool isOpaque = (src.format == PIXEL_FMT_RGBX_8888);
        int x0 = std::max(0, dstX);
        int y0 = std::max(0, dstY);
        int x1 = std::min(g_fbWidth, dstX + src.w);
        int y1 = std::min(g_fbHeight, dstY + src.h);
        for (int y = y0; y < y1; y++) {
            const uint32_t *srow = reinterpret_cast<const uint32_t *>(sp + static_cast<size_t>(y - dstY) * srcStride);
            uint32_t *drow = reinterpret_cast<uint32_t *>(dst + static_cast<size_t>(y) * g_fbStride);
            for (int x = x0; x < x1; x++) {
                uint32_t p = srow[x - dstX];
                if (swapRB) {
                    p = (p & 0xff00ff00u) | ((p & 0x00ff0000u) >> 16) | ((p & 0x000000ffu) << 16);
                }
                if (!blend || isOpaque) {
                    drow[x] = p | 0xff000000u;
                    continue;
                }
                uint32_t a = (p >> 24) & 0xff;
                if (a == 0) {
                    continue;
                }
                if (a == 255) {
                    drow[x] = p;
                    continue;
                }
                uint32_t d = drow[x];
                uint32_t ia = 255 - a;
                uint32_t b = (((p & 0x000000ffu) * a) + ((d & 0x000000ffu) * ia)) / 255;
                uint32_t g = (((p & 0x0000ff00u) * a) + ((d & 0x0000ff00u) * ia)) / 255 & 0x0000ff00u;
                uint32_t r = (((p & 0x00ff0000u) * a) + ((d & 0x00ff0000u) * ia)) / 255 & 0x00ff0000u;
                drow[x] = 0xff000000u | r | g | b;
            }
        }
        munmap(srcMap, mapLen);
    };
    if (g_client.fd >= 0 && g_client.w > 0 && g_client.h > 0) {
        copyBuf(g_client, 0, 0, false);
    }
    std::vector<std::pair<uint32_t, LayerState *>> layers;
    for (auto &kv : g_layers) {
        if (kv.second.buffer.fd >= 0 && kv.second.buffer.w > 0 && kv.second.buffer.h > 0) {
            layers.emplace_back(kv.second.zorder, &kv.second);
        }
    }
    std::sort(layers.begin(), layers.end(), [](const auto &a, const auto &b) {
        return a.first < b.first;
    });
    for (auto &item : layers) {
        LayerState *ls = item.second;
        int lx = 0, ly = 0;
        if (ls->rect.w > 0 && ls->rect.h > 0) {
            lx = ls->rect.x;
            ly = ls->rect.y;
        }
        copyBuf(ls->buffer, lx, ly, true);
    }
    if (logThis) {
        FakeLog("present composite clientFd=%d client=%dx%d layers=%zu\n",
            g_client.fd, g_client.w, g_client.h, layers.size());
    }
}
} // namespace

extern "C" int32_t RegHotPlugCallback(HotPlugCallback cb, void* data)
{
    FakeLog("RegHotPlugCallback cb=%p data=%p\n", (void*)cb, data);
    std::lock_guard<std::mutex> lk(g_mutex);
    g_hotplugCb = cb;
    g_hotplugData = data;
    if (cb != nullptr) {
        cb(0, true, data);
    }
    return 0;
}

extern "C" int32_t GetDisplayCapability(uint32_t devId, DisplayCapability& info)
{
    (void)devId;
    info.name = "QEMU";
    info.type = DISP_INTF_MIPI;
    info.phyWidth = 1280;
    info.phyHeight = 800;
    info.supportLayers = 8;
    info.virtualDispCount = 0;
    info.supportWriteBack = false;
    info.propertyCount = 0;
    info.props.clear();
    return 0;
}

extern "C" int32_t GetDisplaySupportedModes(uint32_t devId, std::vector<DisplayModeInfo>& modes)
{
    (void)devId;
    DisplayModeInfo mode;
    mode.width = 1280;
    mode.height = 800;
    mode.freshRate = 60;
    mode.id = 0;
    modes.clear();
    modes.push_back(mode);
    return 0;
}

extern "C" int32_t GetDisplayMode(uint32_t devId, uint32_t& modeId)
{
    (void)devId;
    modeId = 0;
    return 0;
}

extern "C" int32_t SetDisplayMode(uint32_t devId, uint32_t modeId)
{
    (void)devId;
    g_modeId = modeId;
    return 0;
}

extern "C" int32_t GetDisplayPowerStatus(uint32_t devId, DispPowerStatus& status)
{
    (void)devId;
    status = POWER_STATUS_ON;
    return 0;
}

extern "C" int32_t SetDisplayPowerStatus(uint32_t devId, DispPowerStatus status)
{
    (void)devId;
    (void)status;
    return 0;
}

extern "C" int32_t GetPanelPowerStatus(uint32_t devId, V1_4::PanelPowerStatus& status)
{
    (void)devId;
    status = V1_4::PANEL_POWER_STATUS_ON;
    return 0;
}

extern "C" int32_t GetDisplayBacklight(uint32_t devId, uint32_t& level)
{
    (void)devId;
    level = 100;
    return 0;
}

extern "C" int32_t SetDisplayBacklight(uint32_t devId, uint32_t level)
{
    (void)devId;
    (void)level;
    return 0;
}

extern "C" int32_t GetDisplayProperty(uint32_t devId, uint32_t id, uint64_t& value)
{
    (void)devId;
    (void)id;
    value = 0;
    return 0;
}

extern "C" int32_t GetDisplayCompChange(uint32_t devId, std::vector<uint32_t>& layers, std::vector<int32_t>& types)
{
    (void)devId;
    layers.clear();
    types.clear();
    return 0;
}

extern "C" int32_t SetDisplayClientCrop(uint32_t devId, const IRect& rect)
{
    (void)devId;
    (void)rect;
    return 0;
}

extern "C" int32_t SetDisplayClientBuffer(uint32_t devId, const BufferHandle& buffer, int32_t fence)
{
    static int cbc = 0;
    if (cbc++ < 10) FakeLog("SetDisplayClientBuffer dev=%u fd=%d w=%d h=%d stride=%d fmt=%d size=%d\n",
        devId, buffer.fd, buffer.width, buffer.height, buffer.stride, buffer.format, buffer.size);
    (void)fence;
    std::lock_guard<std::mutex> lk(g_mutex);
    CloseBuf(g_client);
    g_client = FromHandle(buffer);
    return 0;
}

extern "C" int32_t SetDisplayClientDamage(uint32_t devId, std::vector<IRect>& rects)
{
    (void)devId;
    (void)rects;
    return 0;
}

extern "C" int32_t SetDisplayVsyncEnabled(uint32_t devId, bool enabled)
{
    FakeLog("SetDisplayVsyncEnabled dev=%u enabled=%d\n", devId, enabled ? 1 : 0);
    std::lock_guard<std::mutex> lk(g_mutex);
    g_vsyncEnabled = enabled;
    if (enabled) {
        EnsureThread();
    }
    return 0;
}

extern "C" int32_t RegDisplayVBlankCallback(uint32_t devId, VBlankCallback cb, void* data)
{
    (void)devId;
    std::lock_guard<std::mutex> lk(g_mutex);
    g_vblankCb = cb;
    g_vblankData = data;
    return 0;
}

extern "C" int32_t GetDisplayReleaseFence(uint32_t devId, std::vector<uint32_t>& layers, std::vector<int32_t>& fences)
{
    (void)devId;
    layers.clear();
    fences.clear();
    return 0;
}

extern "C" int32_t CreateVirtualDisplay(uint32_t width, uint32_t height, int32_t& format, uint32_t& devId)
{
    (void)width; (void)height; format = PIXEL_FMT_RGBA_8888; devId = 1; return 0;
}
extern "C" int32_t DestroyVirtualDisplay(uint32_t devId) { (void)devId; return 0; }
extern "C" int32_t SetVirtualDisplayBuffer(uint32_t devId, const BufferHandle& buffer, const int32_t fence)
{
    (void)devId; (void)buffer; (void)fence; return 0;
}
extern "C" int32_t SetDisplayProperty(uint32_t devId, uint32_t id, uint64_t value)
{
    (void)devId; (void)id; (void)value; return 0;
}

extern "C" int32_t Commit(uint32_t devId, int32_t& fence)
{
    static int commitCount = 0;
    if (commitCount++ < 20) FakeLog("Commit dev=%u count=%d\n", devId, commitCount);
    {
        std::lock_guard<std::mutex> lk(g_mutex);
        PresentLocked();
    }
    fence = -1;
    return 0;
}

extern "C" int32_t CreateLayer(uint32_t devId, const LayerInfo& layerInfo, uint32_t& layerId)
{
    (void)devId;
    (void)layerInfo;
    std::lock_guard<std::mutex> lk(g_mutex);
    layerId = g_nextLayer++;
    LayerState st;
    g_layers[layerId] = st;
    return 0;
}

extern "C" int32_t DestroyLayer(uint32_t devId, uint32_t layerId)
{
    (void)devId;
    std::lock_guard<std::mutex> lk(g_mutex);
    auto it = g_layers.find(layerId);
    if (it != g_layers.end()) {
        CloseBuf(it->second.buffer);
        g_layers.erase(it);
    }
    return 0;
}

extern "C" int32_t PrepareDisplayLayers(uint32_t devId, bool& needFlushFb)
{
    FakeLog("PrepareDisplayLayers dev=%u layers=%zu\n", devId, g_layers.size());
    needFlushFb = false;
    return 0;
}

extern "C" int32_t SetLayerAlpha(uint32_t devId, uint32_t layerId, const LayerAlpha& alpha)
{
    (void)devId; (void)layerId; (void)alpha; return 0;
}
extern "C" int32_t SetLayerRegion(uint32_t devId, uint32_t layerId, const IRect& rect)
{
    (void)devId;
    std::lock_guard<std::mutex> lk(g_mutex);
    auto it = g_layers.find(layerId);
    if (it != g_layers.end()) it->second.rect = rect;
    return 0;
}
extern "C" int32_t SetLayerCrop(uint32_t devId, uint32_t layerId, const IRect& rect)
{
    (void)devId; (void)layerId; (void)rect; return 0;
}
extern "C" int32_t SetLayerZorder(uint32_t devId, uint32_t layerId, uint32_t zorder)
{
    (void)devId;
    std::lock_guard<std::mutex> lk(g_mutex);
    auto it = g_layers.find(layerId);
    if (it != g_layers.end()) it->second.zorder = zorder;
    return 0;
}
extern "C" int32_t SetLayerPreMulti(uint32_t devId, uint32_t layerId, bool preMul)
{
    (void)devId; (void)layerId; (void)preMul; return 0;
}
extern "C" int32_t SetLayerTransformMode(uint32_t devId, uint32_t layerId, TransformType type)
{
    (void)devId; (void)layerId; (void)type; return 0;
}
extern "C" int32_t SetLayerDirtyRegion(uint32_t devId, uint32_t layerId, const std::vector<IRect>& rects)
{
    (void)devId; (void)layerId; (void)rects; return 0;
}
extern "C" int32_t SetLayerVisibleRegion(uint32_t devId, uint32_t layerId, std::vector<IRect>& rects)
{
    (void)devId; (void)layerId; (void)rects; return 0;
}
extern "C" int32_t SetLayerBuffer(uint32_t devId, uint32_t layerId, const BufferHandle& buffer, int32_t fence)
{
    static int lbc = 0;
    if (lbc++ < 10) FakeLog("SetLayerBuffer dev=%u layer=%u fd=%d w=%d h=%d stride=%d fmt=%d size=%d\n",
        devId, layerId, buffer.fd, buffer.width, buffer.height, buffer.stride, buffer.format, buffer.size);
    (void)fence;
    std::lock_guard<std::mutex> lk(g_mutex);
    auto it = g_layers.find(layerId);
    if (it == g_layers.end()) {
        it = g_layers.emplace(layerId, LayerState()).first;
    }
    CloseBuf(it->second.buffer);
    it->second.buffer = FromHandle(buffer);
    return 0;
}
extern "C" int32_t SetLayerCompositionType(uint32_t devId, uint32_t layerId, CompositionType type)
{
    (void)devId;
    std::lock_guard<std::mutex> lk(g_mutex);
    auto it = g_layers.find(layerId);
    if (it != g_layers.end()) it->second.comp = type;
    return 0;
}
extern "C" int32_t SetLayerBlendType(uint32_t devId, uint32_t layerId, BlendType type)
{
    (void)devId; (void)layerId; (void)type; return 0;
}
extern "C" int32_t SetLayerMaskInfo(uint32_t devId, uint32_t layerId, const MaskInfo maskInfo)
{
    (void)devId; (void)layerId; (void)maskInfo; return 0;
}
extern "C" int32_t SetLayerColor(uint32_t devId, uint32_t layerId, const LayerColor& layerColor)
{
    (void)devId; (void)layerId; (void)layerColor; return 0;
}
extern "C" int32_t RegSeamlessChangeCallback(SeamlessChangeCallback cb, void* data)
{
    (void)cb; (void)data; return 0;
}
extern "C" int32_t GetDisplaySupportedModesExt(uint32_t devId, std::vector<V1_1::DisplayModeInfoExt>& modes)
{
    (void)devId;
    modes.clear();
    return 0;
}
extern "C" int32_t SetDisplayModeAsync(uint32_t devId, uint32_t modeId, ModeCallback cb, void* data)
{
    (void)devId; (void)modeId; (void)cb; (void)data; return 0;
}
extern "C" int32_t GetDisplayVBlankPeriod(uint32_t devId, uint64_t& period)
{
    (void)devId; period = 16666666; return 0;
}
extern "C" int32_t SetLayerPerFrameParameter(uint32_t devId, uint32_t layerId, const std::string& key,
    const std::vector<int8_t>& value)
{
    (void)devId; (void)layerId; (void)key; (void)value; return 0;
}
extern "C" int32_t SetDisplayPerFrameParameter(uint32_t devId, const std::string& key,
    const std::vector<int8_t>& value)
{
    (void)devId; (void)key; (void)value; return 0;
}
extern "C" int32_t GetSupportedLayerPerFrameParameterKey(std::vector<std::string>& keys)
{
    keys.clear(); return 0;
}
extern "C" int32_t SetDisplayOverlayResolution(uint32_t devId, uint32_t width, uint32_t height)
{
    (void)devId; (void)width; (void)height; return 0;
}
extern "C" int32_t RegRefreshCallback(RefreshCallback cb, void* data)
{
    std::lock_guard<std::mutex> lk(g_mutex);
    g_refreshCb = cb;
    g_refreshData = data;
    return 0;
}
extern "C" int32_t GetDisplaySupportedColorGamuts(uint32_t devId, std::vector<ColorGamut>& gamuts)
{
    (void)devId;
    gamuts.clear();
    gamuts.push_back(COLOR_GAMUT_SRGB);
    return 0;
}
extern "C" int32_t GetHDRCapabilityInfos(uint32_t devId, HDRCapability& info)
{
    (void)devId;
    info.formatCount = 0;
    info.formats.clear();
    info.maxLum = 0;
    info.maxAverageLum = 0;
    info.minLum = 0;
    return 0;
}
extern "C" int32_t RegDisplayVBlankIdleCallback(VBlankIdleCallback cb, void* data)
{
    (void)cb; (void)data; return 0;
}
extern "C" int32_t SetDisplayConstraint(uint32_t devId, uint64_t frameID, uint64_t ns, uint32_t type)
{
    (void)devId; (void)frameID; (void)ns; (void)type; return 0;
}
extern "C" int32_t UpdateHardwareCursor(uint32_t devId, int32_t x, int32_t y, BufferHandle* buffer)
{
    (void)devId; (void)x; (void)y; (void)buffer; return 0;
}
extern "C" int32_t EnableHardwareCursorStats(uint32_t devId, bool enable)
{
    (void)devId; (void)enable; return 0;
}
extern "C" int32_t GetHardwareCursorStats(uint32_t devId, uint32_t& frameCount, uint32_t& vsyncCount)
{
    (void)devId; frameCount = 0; vsyncCount = 0; return 0;
}
extern "C" int32_t SetDisplayActiveRegion(uint32_t devId, const IRect& rect)
{
    (void)devId; (void)rect; return 0;
}
extern "C" int32_t FastPresent(uint32_t devId, const V1_2::PresentParam& param,
    const std::vector<BufferHandle*>& inHandles)
{
    (void)devId; (void)param; (void)inHandles; return 0;
}
extern "C" int32_t ClearDisplayClientBuffer(uint32_t devId)
{
    (void)devId;
    std::lock_guard<std::mutex> lk(g_mutex);
    CloseBuf(g_client);
    return 0;
}
extern "C" int32_t ClearLayerBuffer(uint32_t devId, uint32_t layerId)
{
    (void)devId;
    std::lock_guard<std::mutex> lk(g_mutex);
    auto it = g_layers.find(layerId);
    if (it != g_layers.end()) CloseBuf(it->second.buffer);
    return 0;
}
extern "C" int32_t GetDisplayIdentificationData(uint32_t devId, uint8_t& portId, std::vector<uint8_t>& edidData)
{
    (void)devId; portId = 0; edidData.clear(); return 0;
}
extern "C" int32_t RegHwcEventCallback(HwcEventCallback cb, void* data)
{
    (void)cb; (void)data; return 0;
}
extern "C" int32_t GetSupportLayerType(uint32_t devId, std::vector<V1_0::LayerType>& types)
{
    (void)devId; types.clear(); types.push_back(LAYER_TYPE_GRAPHIC); types.push_back(LAYER_TYPE_OVERLAY); return 0;
}
extern "C" int32_t SetTunnelLayerId(uint32_t devId, uint32_t layerId, uint64_t tunnelId)
{
    (void)devId; (void)layerId; (void)tunnelId; return 0;
}
extern "C" int32_t SetTunnelLayerProperty(uint32_t devId, uint32_t layerId, uint32_t property)
{
    (void)devId; (void)layerId; (void)property; return 0;
}
extern "C" int32_t SetTunnelLayerPosition(uint32_t devId, uint64_t tunnelId, int32_t x, int32_t y)
{
    (void)devId; (void)tunnelId; (void)x; (void)y; return 0;
}
extern "C" int32_t SetTunnelLayerBuffer(uint32_t devId, uint64_t tunnelId, const BufferHandle* inHandle,
    const int32_t acquireFence)
{
    (void)devId; (void)tunnelId; (void)inHandle; (void)acquireFence; return 0;
}
extern "C" int32_t CommitTunnelLayer(uint32_t devId, uint64_t tunnelId, int32_t& releaseFence)
{
    (void)devId; (void)tunnelId; releaseFence = -1; return 0;
}
extern "C" int32_t GetDisplayConnectionType(uint32_t devId, V1_4::DisplayConnectionType& outType)
{
    (void)devId; outType = V1_4::DISPLAY_CONNECTION_TYPE_INTERNAL; return 0;
}
extern "C" int32_t GetDisplayClientTargetProperty(uint32_t devId, int32_t& pixelFormat, int32_t& dataspace)
{
    (void)devId; pixelFormat = PIXEL_FMT_RGBA_8888; dataspace = 0; return 0;
}
extern "C" int32_t SetDisplayColorGamut(uint32_t devId, ColorGamut gamut)
{
    (void)devId; (void)gamut; return 0;
}
extern "C" int32_t GetDumpInfo(std::string& result)
{
    result.clear(); return 0;
}
extern "C" int32_t UpdateConfig(std::string& result)
{
    result.clear(); return 0;
}
