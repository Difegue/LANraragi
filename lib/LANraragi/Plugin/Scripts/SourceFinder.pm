package LANraragi::Plugin::Scripts::SourceFinder;

use strict;
use warnings;
no warnings 'uninitialized';

use Mojo::UserAgent;
use LANraragi::Utils::Logging qw(get_plugin_logger);
use LANraragi::Model::Stats;
use LANraragi::Utils::String qw(trim_url);

sub get_eh_url_variants {
    my ($url) = @_;
    my @variants = ($url);

    # We check both the other domain (EH/Ex) and the other type (g/mpv). 
    if ( $url =~ m{^(?:https?://)?(?:www\.)?(?:e-hentai|exhentai)\.org/(?:g|mpv)/(\d+)/([0-9a-z]+)$}i )
    {
        my ( $gid, $token ) = ( $1, $2 );
        for my $domain ( "e-hentai.org", "exhentai.org" ) {
            for my $type ( "g", "mpv" ) {
                push @variants, "$domain/$type/$gid/$token";
            }
        }
    }

    my %seen;
    return grep { !$seen{$_}++ } @variants;
}

#Meta-information about your plugin.
sub plugin_info {

    return (
        #Standard metadata
        name        => "Source Finder",
        type        => "script",
        namespace   => "urlfinder",
        author      => "Difegue",
        version     => "2.1",
        description => "Looks in the database if an archive has a 'source:' tag matching the given URL.",
        icon =>
          "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAIAAAAC64paAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAABZSURBVDhPzY5JCgAhDATzSl+e/2irOUjQSFzQog5hhqIl3uBEHPxIXK7oFXwVE+Hj5IYX4lYVtN6MUW4tGw5jNdjdt5bLkwX1q2rFU0/EIJ9OUEm8xquYOQFEhr9vvu2U8gAAAABJRU5ErkJggg==",
        oneshot_arg => "URL to search."
    );

}

# Mandatory function to be implemented by your script
sub run_script {
    shift;
    my $lrr_info = shift;                 # Global info hash
    my $logger   = get_plugin_logger();

    # Only info we need is the URL to search
    my $url = $lrr_info->{oneshot_param};
    $logger->debug( "Looking for URL " . $url );

    $url = trim_url($url);

    if ( $url eq "" ) {
        return ( error => "No URL specified!", total => 0 );
    }

    # For most URLs, this just checks $url. For EH/Ex URLs, it also generates variants with different domains and types.
    for my $candidate ( get_eh_url_variants($url) ) {
        my $recorded_id = LANraragi::Model::Stats::is_url_recorded($candidate);
        if ($recorded_id) {
            return (
                total => 1,
                id    => $recorded_id
            );
        }
    }

    return ( error => "URL not found in database.", total => 0 );
}

1;
