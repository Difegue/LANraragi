use strict;
use warnings;
use v5.36;

# Checks for a resizer's downsample_for_hashing, shared by VipsResizer.t and ImageMagickResizer.t.

use Test::More;
use Image::Magick;

sub encode_image ( $img, $magick, $quality = 90, $depth = 8 ) {
    my $copy = $img->Clone;
    $copy->Set( magick => $magick, quality => $quality, depth => $depth );
    return ( $copy->ImageToBlob )[0];
}

sub max_difference ( $x, $y ) {
    my @x = unpack( 'C*', $x );
    my @y = unpack( 'C*', $y );
    my $max = 0;
    for ( 0 .. $#x ) { my $d = abs( $x[$_] - $y[$_] ); $max = $d if $d > $max }
    return $max;
}

sub test_downsample_for_hashing ($resizer) {

    # Black on the left 4 of 9 columns, white on the rest
    my $page = Image::Magick->new( size => '900x800' );
    $page->Read('xc:white');
    $page->Draw( primitive => 'rectangle', points => '0,0 399,799', fill => 'black' );

    # checking that output from downsampling stays sharp and in the right order
    my $pixels = $resizer->downsample_for_hashing( encode_image( $page, 'png' ) );
    is( length($pixels), 72, "9x8 pixels, one byte each" );
    my $row = pack( 'C*', (0) x 4, (255) x 5 );
    cmp_ok( max_difference( $pixels, $row x 8 ), '<=', 10, "keeps the layout, row by row" );

    # A color page with alpha still comes out as one band
    my $rgba = Image::Magick->new( size => '300x200' );
    $rgba->Read('xc:rgba(200,30,30,0.5)');
    is( length( $resizer->downsample_for_hashing( encode_image( $rgba, 'png' ) ) ), 72, "alpha channel is dropped" );

    # Saturated red is gray 127 (luminance in linear light), not 54 (weighted gamma-encoded values)
    my $red = Image::Magick->new( size => '200x200' );
    $red->Read('xc:#ff0000');
    my $red_pixels = $resizer->downsample_for_hashing( encode_image( $red, 'png' ) );
    cmp_ok( max_difference( $red_pixels, chr(127) x 72 ), '<=', 1, "saturated red comes out as gray 127" );

    # The same page saved in different formats and bit depths gives (almost) the same pixels
    my $gradient = Image::Magick->new( size => '1200x1700' );
    $gradient->Read('gradient:#203060-#e0c080');
    $gradient->Draw( primitive => 'ellipse', points => '400,500 300,400 0,360', fill => '#a03020' );
    my $ref = $resizer->downsample_for_hashing( encode_image( $gradient, 'png' ) );

    my $png16 = $resizer->downsample_for_hashing( encode_image( $gradient, 'png', 90, 16 ) );
    cmp_ok( max_difference( $ref, $png16 ), '<=', 1, "16-bit PNG comes out as the same 8-bit values" );

    for my $format (qw(jpg webp)) {
        my $got = $resizer->downsample_for_hashing( encode_image( $gradient, $format, 80 ) );
        cmp_ok( max_difference( $ref, $got ), '<=', 8, "$format pixels stay close to PNG" );
    }

    eval { $resizer->downsample_for_hashing("not an image") };
    ok( $@, "unreadable data dies" );
}

1;
