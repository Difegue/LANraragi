package LANraragi::Model::Duplicates;

# Library-wide duplicate detection using perceptual hashes of each archive's cover thumbnail.
# The hashing/matching math lives in LANraragi::Utils::Duplicates; this module deals with
# reading thumbnails and storing the groups in Redis.

use v5.36;

use strict;
use warnings;

use Time::HiRes qw(time);
use Mojo::File;
use Mojo::JSON qw(encode_json);

use LANraragi::Model::Config;
use LANraragi::Utils::Logging    qw(get_logger);
use LANraragi::Utils::Resizer    qw(get_resizer);
use LANraragi::Utils::Duplicates qw(dhash_from_pixels find_cover_duplicates groups_from_relations);

sub _save_groups ( $redis_cfg, $groups ) {
    $redis_cfg->del("LRR_DUPLICATE_GROUPS");
    for my $group (@$groups) {
        my $key = join '', map { substr( $_, 0, 10 ) } @$group;
        $redis_cfg->hset( "LRR_DUPLICATE_GROUPS", "dupgp_$key", encode_json($group) );
    }
}

# Hash an archive's cover thumbnail. Returns undef if it has none yet or it is blank; dies if it can't be read.
sub hash_cover ( $thumbdir, $id ) {
    my $base = "$thumbdir/" . substr( $id, 0, 2 ) . "/$id";
    my ($file) = grep { -e $_ } ( "$base.jpg", "$base.jxl" );
    return unless $file;
    return dhash_from_pixels( get_resizer()->downsample_for_hashing( Mojo::File->new($file)->slurp ) );
}

# Compare every archive's cover and replace the stored duplicate groups.
sub scan ($threshold) {
    my $logger   = get_logger( "Duplicates", "lanraragi" );
    my $start    = time;
    my $thumbdir = LANraragi::Model::Config->get_thumbdir;

    $logger->info("Starting duplicate scan (threshold = $threshold)");

    my $redis = LANraragi::Model::Config->get_redis;
    my @ids   = $redis->keys('????????????????????????????????????????');
    $redis->quit;

    my ( %cover_by_id, $missing, $failed );
    for my $id (@ids) {
        my $hash = eval { hash_cover( $thumbdir, $id ) };
        if ($@) {
            $failed++;
            $logger->warn("Couldn't read the cover thumbnail of $id: $@");
        } elsif ( defined $hash ) {
            $cover_by_id{$id} = $hash;
        } else {
            $missing++;
        }
    }
    my $hashed = time;

    my $cover_pairs = find_cover_duplicates( \%cover_by_id, $threshold );
    my $groups      = groups_from_relations($cover_pairs);
    my $redis_cfg   = LANraragi::Model::Config->get_redis_config;
    _save_groups( $redis_cfg, $groups );
    $redis_cfg->quit;

    $logger->info(
        sprintf "Duplicate scan done in %.1fs (covers %.1fs, matching %.1fs): %d groups from %d covers (%d archives without a usable cover, %d unreadable)",
        time - $start, $hashed - $start, time - $hashed, scalar @$groups, scalar keys %cover_by_id, $missing // 0, $failed // 0 );
}

1;
