package LANraragi::Utils::VipsResizer;

use v5.36;

use strict;
use warnings;
use utf8;

use LANraragi::Utils::Vips;
use LANraragi::Utils::Logging qw(get_logger);

sub new {
    my $class = shift;

    my $self = { logger => get_logger( "VIPS", "lanraragi" ), };
    LANraragi::Utils::Vips::init("LANraragi");

    return bless $self, $class;
}

sub resize_page ( $self, $content, $quality, $format ) {
    $self->{logger}->trace("Resizing page");
    my $img = LANraragi::Utils::Vips::resize_to_width( $content, 1064 );

    # Set format to jpeg and quality
    my $buffer = LANraragi::Utils::Vips::write_to_buffer( $img, ".$format", $quality );
    LANraragi::Utils::Vips::unref_image($img);
    return $buffer;
}

sub resize_thumbnail ( $self, $content, $quality, $use_hq, $format ) {
    $self->{logger}->trace("VIPS: Resizing page");
    my $img = LANraragi::Utils::Vips::fit_resize( $content, 500, 1000 );

    my $buffer = LANraragi::Utils::Vips::write_to_buffer( $img, ".$format", $quality );
    LANraragi::Utils::Vips::unref_image($img);
    return $buffer;
}


# Shrink an image to exactly 9x8 pixels (ignoring aspect ratio) 8-bit grayscale in a linear array
# Dies if the image can't be read
sub downsample_for_hashing ( $self, $content ) {
    # size of the box pixels are averaged within to get a clean downsampling
    my $block_size = 32;
    # array of temporary images allocated so we can free them
    my @images;
    my $pixels = eval {
        # initial resize to make it an integer size of the box, since libvips 'shrink' only works on integer sizes
        push @images, LANraragi::Utils::Vips::stretch_resize( $content, 9 * $block_size, 8 * $block_size );
        push @images, LANraragi::Utils::Vips::shrink( $images[-1], $block_size, $block_size );
        push @images, LANraragi::Utils::Vips::grayscale( $images[-1] );

        # Drop the alpha channel if there is one
        push @images, LANraragi::Utils::Vips::extract_band( $images[-1], 0 ) if LANraragi::Utils::Vips::bands( $images[-1] ) > 1;

        LANraragi::Utils::Vips::write_to_memory( $images[-1] );
    };
    my $err = $@;
    LANraragi::Utils::Vips::unref_image($_) for @images;
    die $err if $err;
    return $pixels;
}

1;
