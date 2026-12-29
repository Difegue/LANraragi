use strict;
use warnings;
use utf8;
use Cwd;

use Mojo::Base 'Mojolicious';

use Test::More;
use Test::MockObject;

# Mock Redis
my $cwd = getcwd;
require $cwd . "/tests/mocks.pl";
setup_redis_mock();

use LANraragi::Utils::String  qw(trim_url);
use LANraragi::Utils::Plugins qw(get_downloader_for_url);
use LANraragi::Model::Config;
use LANraragi::Plugin::Scripts::SourceFinder;
use LANraragi::Plugin::Download::EHentai;

my $gid     = "12345678";
my $token   = "d3adb33f";
my $eh_g    = "https://e-hentai.org/g/$gid/$token/";
my $eh_mpv  = "https://e-hentai.org/mpv/$gid/$token/";
my $ex_g    = "https://exhentai.org/g/$gid/$token/";
my $ex_mpv  = "https://exhentai.org/mpv/$gid/$token/";
note("trim_url tests");

is( trim_url($eh_mpv), "e-hentai.org/mpv/$gid/$token", 'e-hentai /mpv/ URL trimmed' );
is( trim_url("https://e-hentai.org/mpv/$gid/$token/?p=1"), "e-hentai.org/mpv/$gid/$token", 'query dropped' );
is( trim_url("https://e-hentai.org/mpv/$gid/$token/#page1"), "e-hentai.org/mpv/$gid/$token", 'fragment dropped' );

is( trim_url("https://example.com/pathname?query=value#hash"),
    "example.com/pathname",
    'non e-hentai URL query and fragment dropped'
);

note("downloader plugin matching tests");

my $redis = LANraragi::Model::Config->get_redis;
$redis->hset( "LRR_PLUGIN_EHDL", "installed_path", "LANraragi/Plugin/Download/EHentai.pm" );

foreach my $url ( $eh_g, $eh_mpv, $ex_g, $ex_mpv ) {
    my $downloader = get_downloader_for_url($url);
    ok( defined $downloader, "downloader found for $url" );
    if ( defined $downloader ) {
        is( $downloader->{namespace}, "ehdl", "downloader is the EHentai plugin for $url" );
    }
}

note("source finder (urlfinder) tests");

my $archive_id = "0" x 40;
my @sources = (
    [ "e-hentai.org/g/10000001/$token", "e-hentai gallery source" ],
    [ "e-hentai.org/mpv/10000002/$token", "e-hentai mpv source" ],
    [ "exhentai.org/g/10000003/$token", "exhentai gallery source" ],
    [ "exhentai.org/mpv/10000004/$token", "exhentai mpv source" ]
);

for my $index ( 0 .. $#sources ) {
    my ( $source, $source_label ) = @{ $sources[$index] };
    $redis->hset( "LRR_URLMAP", $source, $archive_id );
    my ($source_id) = $source =~ m{/(?:g|mpv)/(\d+)/};

    for my $domain ( "e-hentai.org", "exhentai.org" ) {
        for my $type ( "g", "mpv" ) {
            my $url = "https://$domain/$type/$source_id/$token/";
            my %res = LANraragi::Plugin::Scripts::SourceFinder::run_script( "", { oneshot_param => $url } );
            is( $res{id}, $archive_id, "urlfinder finds $source_label from $domain/$type" );
        }
    }
}

done_testing();
