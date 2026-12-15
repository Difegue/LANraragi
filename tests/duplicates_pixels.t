use strict;
use warnings;
use utf8;

# Turning real images into fingerprints, through both resizers.

use Test::More;
use Image::Magick;
use Test::MockModule;
use Cwd qw(getcwd);

my $cwd = getcwd();
require "$cwd/tests/mocks.pl";
my $logging = Test::MockModule->new("LANraragi::Utils::Logging");
$logging->redefine( "get_logger", get_logger_mock() );
setup_redis_mock();

use LANraragi::Utils::Vips;
use LANraragi::Utils::VipsResizer;
use LANraragi::Utils::ImageMagickResizer;
use LANraragi::Utils::Duplicates qw(dhash_from_pixels);

# Number of differing bits between two hex hashes
sub hamming_distance { return unpack( "%32b*", pack( "H16", $_[0] ) ^ pack( "H16", $_[1] ) ) }

# A page with some structure, saved as a full-size JPEG and as a smaller, harder compressed copy
my $page = Image::Magick->new( size => '1200x1700' );
$page->Read('gradient:#203060-#e0c080');
$page->Draw( primitive => 'ellipse',   points => '400,500 300,400 0,360', fill => '#a03020' );
$page->Draw( primitive => 'rectangle', points => '700,900 1100,1500',     fill => '#10a050' );

sub jpeg {
    my ( $img, $quality, $geometry ) = @_;
    my $copy = $img->Clone;
    $copy->Resize( geometry => $geometry ) if $geometry;
    $copy->Set( magick => 'jpg', quality => $quality );
    return ( $copy->ImageToBlob )[0];
}

my $original = jpeg( $page, 90 );
my $copy     = jpeg( $page, 40, '600x' );
my $blank    = do { my $b = Image::Magick->new( size => '600x800' ); $b->Read('xc:white'); jpeg( $b, 90 ) };

my @resizers = ( LANraragi::Utils::ImageMagickResizer->new );
push @resizers, LANraragi::Utils::VipsResizer->new if LANraragi::Utils::Vips::is_vips_loaded();

for my $resizer (@resizers) {
    my $name = ref $resizer;
    my $hash = sub { dhash_from_pixels( $resizer->downsample_for_hashing( $_[0] ) ) };

    my ( $h_original, $h_copy ) = ( $hash->($original), $hash->($copy) );
    ok( defined $h_original && defined $h_copy, "$name: pages get a fingerprint" );
    cmp_ok( hamming_distance( $h_original, $h_copy ), '<=', 6, "$name: smaller recompressed copy stays within the default threshold" );
    is( scalar $hash->($blank), undef, "$name: blank page is skipped" );
}

done_testing();
