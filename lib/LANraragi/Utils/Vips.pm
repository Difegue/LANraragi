package LANraragi::Utils::Vips;


use v5.36;

use strict;
use warnings;

use Config;

use FFI::Platypus;
use FFI::Platypus::Buffer qw( buffer_to_scalar );
use FFI::CheckLib qw( find_lib );

use constant IS_UNIX => ( $Config{osname} ne 'MSWin32' );

our $VIPS_LOADED = 0;
my $vips_ffi = undef;
my $glib_ffi = undef;
my $gobject_ffi = undef;

if (IS_UNIX) {
    my @vips_libs = find_lib(lib => [ 'vips', 'vips-42' ]);
    my $lib_path;

    if (@vips_libs) {
        $VIPS_LOADED = 1;
        $lib_path = $vips_libs[0];
    }
    else {
        warn "Could not find libvips. Some functions will not be available.\n";
        $lib_path = undef;
    }

    # The required glib/gobject stuff seems to be bundled with libvips
    $vips_ffi = FFI::Platypus->new(
        api => 2,
        lib => $lib_path,
    );
    $glib_ffi = $vips_ffi;
    $gobject_ffi = $vips_ffi;
} else {
    $vips_ffi = FFI::Platypus->new(
        api => 2,
        lib => find_lib( lib => [ 'vips', 'vips-42' ] ),
    );

    $gobject_ffi = FFI::Platypus->new(
        api => 2,
        lib => find_lib( lib => [ 'gobject' ] ),
    );

    $glib_ffi = FFI::Platypus->new(
        api => 2,
        lib => find_lib( lib => [ 'glib' ] ),
    );
    $VIPS_LOADED = 1;
}

if ($VIPS_LOADED) {
    # Define custom types
    $vips_ffi->type('opaque' => 'VipsImage');
    $gobject_ffi->type('opaque' => 'GObject');

    # Attach libvips functions
    $vips_ffi->attach( vips_init => ['string'] => 'int' );
    $vips_ffi->attach( vips_error_buffer => [] => 'string' );
    $vips_ffi->attach( vips_error_clear => [] => 'void' );
    $vips_ffi->attach( vips_cache_set_max => ['int'] => 'void' );;
    $vips_ffi->attach( vips_image_new_from_file => ['string'] => ['opaque'] => 'VipsImage' );
    $vips_ffi->attach( vips_resize => ['VipsImage', 'VipsImage*', 'double'] => ['opaque'] => 'int' );
    $vips_ffi->attach( vips_jpegsave => ['VipsImage', 'string'] => ['opaque'] => 'int' );
    $vips_ffi->attach( vips_image_write_to_buffer => ['VipsImage', 'string', 'opaque*', 'size_t*'] => ['string', 'int', 'opaque'] => 'int' );
    $gobject_ffi->attach( g_object_unref => ['GObject'] => 'void' );
    $glib_ffi->attach( g_free => ['opaque'] => 'void' );
    $vips_ffi->attach( vips_image_new_from_buffer => ['string', 'size_t', 'string'] => ['opaque'] => 'VipsImage' );
    $vips_ffi->attach( vips_image_get_width => ['VipsImage'] => 'int' );
    $vips_ffi->attach( vips_image_get_height => ['VipsImage'] => 'int' );
    $vips_ffi->attach( vips_image_get_bands => ['VipsImage'] => 'int' );
    $vips_ffi->attach( vips_image_get_n_pages => ['VipsImage'] => 'int' );
    $vips_ffi->attach( vips_black => ['VipsImage*', 'int', 'int'] => ['opaque'] => 'int' );
    $vips_ffi->attach( vips_crop => ['VipsImage', 'VipsImage*', 'int', 'int', 'int', 'int'] => ['opaque'] => 'int' );
    $vips_ffi->attach( vips_colourspace => ['VipsImage', 'VipsImage*', 'int'] => ['opaque'] => 'int' );
    $vips_ffi->attach( vips_pngsave => ['VipsImage', 'string'] => ['opaque'] => 'int' );
    $vips_ffi->attach( vips_thumbnail_buffer => ['string', 'size_t', 'VipsImage*', 'int'] => ['string', 'int', 'string', 'int', 'opaque'] => 'int' );
    $vips_ffi->attach( vips_shrink => ['VipsImage', 'VipsImage*', 'double', 'double'] => ['opaque'] => 'int' );
    $vips_ffi->attach( vips_extract_band => ['VipsImage', 'VipsImage*', 'int'] => ['opaque'] => 'int' );
    $vips_ffi->attach( vips_image_write_to_memory => ['VipsImage', 'size_t*'] => 'opaque' );
} else {
    # Dummy functions if libvips is not loaded
    *vips_init = sub { die "libvips is not loaded. Cannot call vips_init." };
    *vips_error_buffer = sub { die "libvips is not loaded. Cannot call vips_error_buffer." };
    *vips_error_clear = sub { die "libvips is not loaded. Cannot call vips_error_clear." };
    *vips_cache_set_max = sub { die "libvips is not loaded. Cannot call vips_cache_set_max." };
    *vips_image_new_from_file = sub { die "libvips is not loaded. Cannot call vips_image_new_from_file." };
    *vips_jpegsave = sub { die "libvips is not loaded. Cannot call vips_jpegsave." };
    *vips_image_write_to_buffer = sub { die "libvips is not loaded. Cannot call vips_image_write_to_buffer." };
    *g_object_unref = sub { die "libvips is not loaded. Cannot call g_object_unref." };
    *g_free = sub { die "libvips is not loaded. Cannot call g_free." };
    *vips_image_new_from_buffer = sub { die "libvips is not loaded. Cannot call vips_image_new_from_buffer." };
    *vips_image_get_width = sub { die "libvips is not loaded. Cannot call vips_image_get_width." };
    *vips_image_get_height = sub { die "libvips is not loaded. Cannot call vips_image_get_height." };
    *vips_image_get_bands = sub { die "libvips is not loaded. Cannot call vips_image_get_bands." };
    *vips_image_get_n_pages = sub { die "libvips is not loaded. Cannot call vips_image_get_n_pages." };
    *vips_black = sub { die "libvips is not loaded. Cannot call vips_black." };
    *vips_crop = sub { die "libvips is not loaded. Cannot call vips_crop." };
    *vips_colourspace = sub { die "libvips is not loaded. Cannot call vips_colourspace." };
    *vips_pngsave = sub { die "libvips is not loaded. Cannot call vips_pngsave." };
    *vips_thumbnail_buffer = sub { die "libvips is not loaded. Cannot call vips_thumbnail_buffer." };
    *vips_shrink = sub { die "libvips is not loaded. Cannot call vips_shrink." };
    *vips_extract_band = sub { die "libvips is not loaded. Cannot call vips_extract_band." };
    *vips_image_write_to_memory = sub { die "libvips is not loaded. Cannot call vips_image_write_to_memory." };
}

# Define VipsInterpretation enum values
use constant VIPS_INTERPRETATION_B_W => 1; # VIPS_INTERPRETATION_B_W
use constant VIPS_SIZE_FORCE => 3; # VIPS_SIZE_FORCE
use constant VIPS_ALIGN_CENTRE => 0; # VIPS_ALIGN_CENTRE
use constant VIPS_INTERESTING_CENTRE => 1;

my $initialized = 0;

sub init ($program_name) {
    if (!$VIPS_LOADED) {
        warn "libvips is not loaded. Cannot initialize Vips.\n";
        return 0; # Indicate failure
    }
    if (!$initialized) {
        my $ret = vips_init($program_name);
        die "Error initializing libvips: ".fetch_and_clear_error() if $ret != 0;
        $initialized = 1;
        vips_cache_set_max(0); # Disable cache
    }
    return 1;
}

sub fetch_and_clear_error() {
    my $error = error_buffer();
    clear_error();
    return $error;
}

sub error_buffer () {
    return vips_error_buffer();
}

sub clear_error () {
    vips_error_clear();
}

sub new_from_file ($filename) {
    my $image = vips_image_new_from_file($filename, undef);
    die "Error creating image from file: ".fetch_and_clear_error() if !$image;
    return $image;
}

sub pdfload_page_dpi ($filename, $page, $dpi) {
    my $func = $vips_ffi->function( vips_pdfload => ['string', 'VipsImage*', 'string', 'int', 'string', 'double'] => ['opaque'] => 'int' );
    my $image;
    my $ret = $func->call($filename, \$image, "page", $page, "dpi", $dpi, undef);
    die "Error creating image from file, page, dpi: ".fetch_and_clear_error() if $ret != 0;
    return $image;
}

sub new_from_buffer ($buffer) {
    my $image = vips_image_new_from_buffer($buffer, length($buffer), "", undef);
    die "Error creating image from buffer: ".fetch_and_clear_error() if !$image;
    return $image;
}

sub width ($image) {
    return vips_image_get_width($image);
}

sub height ($image) {
    return vips_image_get_height($image);
}

sub bands ($image) {
    return vips_image_get_bands($image);
}

# Returns the number of pages, useful for PDFs
sub get_n_pages ($image) {
    return vips_image_get_n_pages($image);
}

sub black ($width, $height) {
    my $out;
    my $ret = vips_black(\$out, $width, $height, undef);
    die "Error creating black image: ".fetch_and_clear_error() if $ret != 0;
    return $out;
}

# Resize the image in $buffer, ignoring aspect ratio
sub stretch_resize($buffer, $target_width, $target_height) {
    my $out;
    my $stretchRet = vips_thumbnail_buffer($buffer, length($buffer), \$out, $target_width, "height", int($target_height), "size", VIPS_SIZE_FORCE, undef);
    die "Error stretching image: ".fetch_and_clear_error if ($stretchRet != 0);
    return $out;
}

# Resize the image in $buffer, respecting aspect ratio and not cropping
sub fit_resize($buffer, $target_width, $target_height) {
    my $out;
    my $fitRet = vips_thumbnail_buffer($buffer, length($buffer), \$out, $target_width, "height", int($target_height), undef);
    die "Error resizing image for fit: ".fetch_and_clear_error() if ($fitRet != 0);
    return $out;
}

# Resize the image, respecting aspect ratio and cropping if needed (focus on center)
sub cover_resize($buffer, $target_width, $target_height) {
    my $out;
    my $func = $vips_ffi->function( 'vips_thumbnail_buffer' => ['string', 'size_t', 'VipsImage*', 'int'] => ['string', 'int', 'string', 'int', 'opaque'] => 'int' );

    my $ret = $func->call($buffer, length($buffer), \$out, $target_width, 'height', $target_height, 'crop', VIPS_INTERESTING_CENTRE, undef);
    die "Error resizing image to width: ".fetch_and_clear_error() if ($ret != 0);
    return $out;
}

# Resize the image, respecting aspect ratio
sub resize_to_width($buffer, $target_width) {
    my $out;
    my $func = $vips_ffi->function( 'vips_thumbnail_buffer' => ['string', 'size_t', 'VipsImage*', 'int'] => ['opaque'] => 'int' );

    my $ret = $func->call($buffer, length($buffer), \$out, $target_width, undef);
    die "Error resizing image to width: ".fetch_and_clear_error() if ($ret != 0);
    return $out;
}

sub crop ($image, $left, $top, $width, $height) {
    my $out;
    my $ret = vips_crop($image, \$out, $left, $top, $width, $height, undef);
    die "Error cropping image: ".fetch_and_clear_error() if ($ret != 0);
    return $out;
}

# Convert to 8-bit grayscale, whatever the input's bit depth. Keeps the alpha channel if there is one.
sub grayscale ($image) {
    my $out;
    my $ret = vips_colourspace($image, \$out, VIPS_INTERPRETATION_B_W, undef);
    die "Error converting to grayscale: ".fetch_and_clear_error() if ($ret != 0);
    return $out;
}

sub jpegsave ($image, $filename) {
    my $c_filename = "$filename\0";
    my $ret = vips_jpegsave($image, $c_filename, undef);
    die "Error saving JPEG: ".fetch_and_clear_error() if ($ret != 0);
    return 1;
}

sub pngsave ($image, $filename) {
    my $c_filename = "$filename\0";
    my $ret = vips_pngsave($image, $c_filename, undef);
    die "Error saving PNG: ".fetch_and_clear_error() if ($ret != 0);
    return 1;
}

sub write_to_buffer ($image, $format, $quality) {
    my $buf;
    my $len;
    my $ret;
    $ret = vips_image_write_to_buffer($image, $format, \$buf, \$len, "Q", $quality, undef);
    if ($ret == 0) {
        my $image_data = buffer_to_scalar($buf, $len);
        g_free($buf);
        return $image_data;
    } else {
        die "Error writing to buffer: ".fetch_and_clear_error();
    }
}

# Shrink by whole factors: each output pixel is the average of a $xfactor x $yfactor block
sub shrink ($image, $xfactor, $yfactor) {
    my $out;
    my $ret = vips_shrink($image, \$out, $xfactor, $yfactor, undef);
    die "Error shrinking image: ".fetch_and_clear_error() if ($ret != 0);
    return $out;
}

sub extract_band ($image, $band) {
    my $out;
    my $ret = vips_extract_band($image, \$out, $band, undef);
    die "Error extracting band: ".fetch_and_clear_error() if ($ret != 0);
    return $out;
}

# The image's raw pixel values, row by row
sub write_to_memory ($image) {
    my $size;
    my $mem = vips_image_write_to_memory($image, \$size);
    die "Error writing image to memory: ".fetch_and_clear_error() if !$mem;
    my $data = buffer_to_scalar($mem, $size);
    g_free($mem);
    return $data;
}

sub unref_image ($image) {
    if (defined $image) {
        g_object_unref($image);
    }
}

sub is_vips_loaded () {
    return $VIPS_LOADED;
}

1;
