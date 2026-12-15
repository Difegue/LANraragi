package LANraragi::Utils::Duplicates;

# Perceptual hashing and matching logic for duplicate detection.
# No LRR, Redis or image library dependencies, so it can be unit tested on its own.
# Images are turned into pixels in LANraragi::Model::Duplicates.

use v5.36;

use strict;
use warnings;

use Exporter 'import';
our @EXPORT_OK = qw(
  DHASH_WIDTH DHASH_HEIGHT
  dhash_from_pixels find_cover_duplicates groups_from_relations
);

use List::Util qw(min max);

# dHash works on a 9x8 grayscale image: comparing each pixel with its right neighbour gives 8x8 = 64 bits.
use constant DHASH_WIDTH  => 9;
use constant DHASH_HEIGHT => 8;

# Pages whose brightest and darkest downscaled pixels are closer than this are considered blank.
# Their hash would be (almost) all zeroes and match every other blank page.
use constant FLAT_PAGE_RANGE => 8;

# Compute a 64-bit difference hash from raw 8-bit grayscale pixels (DHASH_WIDTH x DHASH_HEIGHT, row-major).
# Returns a 16-character hex string, or undef if the page carries too little information (blank/flat).
sub dhash_from_pixels ($pixels) {
    my @p = unpack( 'C*', $pixels );
    die "Expected " . ( DHASH_WIDTH * DHASH_HEIGHT ) . " pixels, got " . scalar(@p) . "\n"
      unless @p == DHASH_WIDTH * DHASH_HEIGHT;

    return if max(@p) - min(@p) < FLAT_PAGE_RANGE;

    my $bits = "";
    for my $y ( 0 .. DHASH_HEIGHT - 1 ) {
        my $row_start = $y * DHASH_WIDTH;
        for my $x ( 0 .. DHASH_WIDTH - 2 ) {
            $bits .= $p[ $row_start + $x ] > $p[ $row_start + $x + 1 ] ? "1" : "0";
        }
    }

    return unpack( 'H16', pack( 'B64', $bits ) );
}

# Find archives whose covers are at most $threshold bits apart, $threshold from 0 to 6.
#
#   $cover_by_id : { archive_id => hex hash of its cover }
#
# Returns the duplicate pairs: [ [ a, b ], ... ] with a lt b.
#
# Close covers are found without comparing every pair, with tables of exact-match keys
# Method from Manku, Jain, Das Sarma, "Detecting near-duplicates for web crawling", WWW 2007
#
# - Split the 64 bit hashes into 8 bytes
# - Build a hashmap for every pair of byte positions you can make from the 8 bytes
#   - ie Byte 0 + Byte 1, Byte 0 + Byte 2, Byte 0 + Byte 3 ... Byte 6 + Byte 7
# - For every hash, use every pair of bytes that make it up; those pairs are the hashmap keys
# - One hashmap at a time: put every hash into it, then brute-force check the hashes
#   that share a key for matches, and drop the hashmap before building the next
# The theory is that since we will have at least 2 matching bytes (ie 6 bytes are allowed
# to differ out of 8), then at least one of the buckets that use a pair of bytes as a key
# will find those matches
sub find_cover_duplicates ( $cover_by_id, $threshold ) {
    die "Threshold must be at most 6 bits, got $threshold\n" if $threshold > 6;

    no warnings 'portable';    # hex() above 0xffffffff, fine on 64-bit Perls
    # convert the hashes to 64 bit numbers so we can mask and XOR them directly
    my %fingerprint = map { $_ => hex $cover_by_id->{$_} } keys %$cover_by_id;
    my @ids         = sort keys %fingerprint;

    my %pairs;
    for my $x ( 0 .. 6 ) {
        for my $y ( $x + 1 .. 7 ) {
            my $key_mask = 0xff << 8 * $x | 0xff << 8 * $y;
            my %buckets;
            # Put each archive in the bucket for its hash's two bytes at these positions
            push @{ $buckets{ $fingerprint{$_} & $key_mask } }, $_ for @ids;

            # Compare every pair within a bucket, keeping those at or below the threshold
            for my $bucket ( values %buckets ) {
                for my $i ( 0 .. $#$bucket - 1 ) {
                    my $id = $bucket->[$i];
                    for my $other ( @$bucket[ $i + 1 .. $#$bucket ] ) {
                        next if unpack( '%64b*', pack( 'Q', $fingerprint{$id} ^ $fingerprint{$other} ) ) > $threshold;

                        # A pair equal on more than two bytes shares a bucket in several tables
                        # Since we have a sorted ID list, the key will be stable and so this de-duplicates
                        $pairs{"$id $other"} = [ $id, $other ];
                    }
                }
            }
        }
    }
    return [ values %pairs ];
}

# Build duplicate groups (connected archives) from duplicate pairs [ a, b ].
# Returns the groups, each a sorted arrayref of archive IDs.
sub groups_from_relations ($relations) {
    # Union-find: each archive points to another one of its group, up to the one that stands for the group

    # %parent_map is a forest of trees pointing up to an arbitrarily selected root node
    my %parent_map;
    my $find_common_root = sub ($x) {
        $x = $parent_map{$x} while defined $parent_map{$x};
        return $x;
    };

    # %found_ids is being used as a simple set so that we know all unique ids that have a mapping
    # we fill it out for convenience while also building the trees for each group
    my %found_ids;
    for my $pair (@$relations) {
        my ( $root_a, $root_b ) = map { $find_common_root->($_) } @$pair;
        # if the pair's roots differ, tuck one root under the other as a subtree
        $parent_map{$root_a} = $root_b if $root_a ne $root_b;
        @found_ids{@$pair} = ( 1, 1 );
    }

    # With the group trees built, we now can build every group according to their common roots
    # find the common root, add to that root's list of archives, sort the archive ids to have stable sorting
    my %groups;
    push @{ $groups{ $find_common_root->($_) } }, $_ for keys %found_ids;
    return [ sort { $a->[0] cmp $b->[0] } map { [ sort @$_ ] } values %groups ];
}

1;
