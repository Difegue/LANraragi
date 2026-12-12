use strict;
use warnings;
use utf8;

use Test::More;

use LANraragi::Utils::Duplicates qw(
  DHASH_WIDTH DHASH_HEIGHT
  dhash_from_pixels find_cover_duplicates groups_from_relations
);

srand(1234);

# Flip $n distinct random bits of a hex hash
sub flip_bits {
    my ( $hex, $n ) = @_;
    my $bits = unpack( 'B64', pack( 'H16', $hex ) );
    my %done;
    while ( keys %done < $n ) {
        my $i = int( rand(64) );
        next if $done{$i}++;
        substr( $bits, $i, 1 ) = substr( $bits, $i, 1 ) eq '1' ? '0' : '1';
    }
    return unpack( 'H16', pack( 'B64', $bits ) );
}

# Number of differing bits between two hex hashes
sub hamming_distance { return unpack( '%32b*', pack( 'H16', $_[0] ) ^ pack( 'H16', $_[1] ) ) }

sub random_hash  { return join '', map { sprintf '%04x', int( rand(65536) ) } 1 .. 4 }
sub random_pages { return map { random_hash() } 1 .. shift }

# --- dhash_from_pixels ---
{
    my $n = DHASH_WIDTH * DHASH_HEIGHT;

    is( scalar dhash_from_pixels( pack( 'C*', (128) x $n ) ), undef, "flat page gives no hash" );

    # Brightness decreasing left to right: every comparison is "left > right" -> all ones
    my @row = map { 250 - $_ * 20 } 0 .. DHASH_WIDTH - 1;
    is( dhash_from_pixels( pack( 'C*', (@row) x DHASH_HEIGHT ) ),           'ffffffffffffffff', "left-to-right gradient" );
    is( dhash_from_pixels( pack( 'C*', ( reverse @row ) x DHASH_HEIGHT ) ), '0000000000000000', "right-to-left gradient" );

    # Uniform brightness shift doesn't change the hash
    my @img      = map { 20 + int( rand(200) ) } 1 .. $n;
    my @brighter = map { $_ + 30 } @img;
    is( dhash_from_pixels( pack( 'C*', @img ) ), dhash_from_pixels( pack( 'C*', @brighter ) ), "robust to brightness shift" );

    eval { dhash_from_pixels("abc") };
    like( $@, qr/Expected 72 pixels/, "wrong pixel count dies" );
}

# --- find_cover_duplicates ---
{
    my @covers = random_pages(20);
    my %lib    = map { ( "a$_" => $covers[$_] ) } 0 .. $#covers;
    $lib{copy1} = flip_bits( $covers[1], 2 );    # re-encoded cover
    $lib{copy2} = $covers[2];                    # identical cover
    $lib{far3}  = flip_bits( $covers[3], 12 );   # a different cover

    is_deeply( groups_from_relations( find_cover_duplicates( \%lib, 5 ) ), [ [qw(a1 copy1)], [qw(a2 copy2)] ], "close covers are duplicates" );
    is_deeply( groups_from_relations( find_cover_duplicates( \%lib, 0 ) ), [ [qw(a2 copy2)] ], "threshold 0 matches identical covers only" );
    is_deeply( find_cover_duplicates( {}, 5 ), [], "empty library" );

    eval { find_cover_duplicates( \%lib, 7 ) };
    like( $@, qr/Threshold must be at most 6 bits/, "threshold above 6 dies" );
}

# groups_from_relations links archives through chains of pairs
{
    is_deeply( groups_from_relations( [ [qw(a b)], [qw(b c)], [qw(e f)] ] ), [ [qw(a b c)], [qw(e f)] ], "groups from chains of pairs" );
}

# Cross-check against comparing every cover with every other one, on covers that make matching hard:
# re-encoded copies, identical covers, and clusters of covers within a few bits of each other
{
    my %lib    = map { ( "a$_" => random_hash() ) } 1 .. 60;
    $lib{"copy$_"} = flip_bits( $lib{"a$_"}, int( rand(9) ) ) for 1 .. 20;
    $lib{"same$_"} = $lib{a21} for 1 .. 3;
    my $base = random_hash();
    $lib{"c$_"} = flip_bits( $base, int( rand(5) ) ) for 1 .. 30;

    my @ids = sort keys %lib;
    for my $threshold ( 0, 1, 3, 5, 6 ) {
        my @slow;
        for my $i ( 0 .. $#ids ) {
            push @slow, map {"$ids[$i] $_"} grep { hamming_distance( $lib{ $ids[$i] }, $lib{$_} ) <= $threshold } @ids[ $i + 1 .. $#ids ];
        }
        my @fast = map {"$_->[0] $_->[1]"} @{ find_cover_duplicates( \%lib, $threshold ) };
        is_deeply( [ sort @fast ], [ sort @slow ], "matching covers agree with brute force (threshold $threshold)" );
    }
}

done_testing();
