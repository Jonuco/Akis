#ifndef C_IMAGE_DECODER_H
#define C_IMAGE_DECODER_H
#include <stdint.h>
#include <stddef.h>

typedef enum {
    BI_PIXEL_FORMAT_RGBA8 = 0,
    BI_PIXEL_FORMAT_RGBA16 = 1,
    BI_PIXEL_FORMAT_RGBA16F = 2
} BIPixelFormat;

typedef struct {
    void *pixels;
    uint32_t width, height;
    BIPixelFormat pixel_format;
    uint8_t *icc_profile;
    size_t icc_size;
    uint16_t color_primaries;
    uint16_t transfer_characteristics;
    uint16_t matrix_coefficients;
    uint8_t full_range;
    uint8_t prefer_cicp;
    uint16_t max_cll;
    uint16_t max_pall;
    float hdr_headroom;
    uint8_t is_hdr;
    uint8_t has_gain_map;
    // Full source size when a RAW was decoded smaller (embedded preview or half size); else zero.
    uint32_t source_width, source_height;
} BIImage;

// Decodes static JPEG, PNG, WebP, AVIF, BMP, TGA, or camera RAW (full size) into premultiplied RGBA pixels
// (rows top to bottom). Caller owns pixels and icc_profile and must free them with bi_free.
int bi_decode(const uint8_t *bytes, size_t size, BIImage *out, char *error, size_t error_size);
// Same as bi_decode, also for camera RAW (DNG, CR2, CR3, NEF, ARW, RAF, ORF, RW2, PEF, ...).
// max_dimension > 0 lets a RAW use its embedded JPEG preview or a half-size decode when either
// is at least that large (or at least half the sensor size); 0 decodes RAW at full resolution.
int bi_decode_sized(const uint8_t *bytes, size_t size, uint32_t max_dimension, BIImage *out, char *error, size_t error_size);
// Returns a TIFF copy of the AVIF EXIF item, or NULL with tiff_size set to zero.
// The caller owns the copy and must release it with bi_free.
uint8_t *bi_copy_avif_exif(const uint8_t *bytes, size_t size, size_t *tiff_size);
void bi_free(void *ptr);
#endif
