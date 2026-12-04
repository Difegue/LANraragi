use strict;
use warnings;
use utf8;

use Test::More;
use Test::MockModule;
use Test::MockObject;
use Archive::Tar;
use File::Temp qw(tempdir);
use Mojo::File 'path';

BEGIN { use_ok('LANraragi::Utils::Archive'); }

# The ignored files regex is read from Redis; default to empty so get_filelist needs no database.
my $ignoredfiles = '';
my $config_mock  = Test::MockModule->new('LANraragi::Model::Config');
$config_mock->mock( 'get_ignoredfiles', sub { return $ignoredfiles } );

note('testing is_apple_signature_like_path...');
{
    my $input    = '__MACOSX/test.png';
    my $expected = 1;
    my $result   = LANraragi::Utils::Archive::is_apple_signature_like_path($input);

    is ( $result, $expected, "File pattern should match apple signature" );
}

{
    my $input    = 'folder/._image.png';
    my $expected = 1;
    my $result   = LANraragi::Utils::Archive::is_apple_signature_like_path($input);

    is ( $result, $expected, "File pattern should match apple signature 2" );
}

{
    my $input    = 'folder/image.png';
    my $expected = 0;
    my $result   = LANraragi::Utils::Archive::is_apple_signature_like_path($input);

    is ( $result, $expected, "Valid PNG should not match apple signature" );
}

{
    my $input    = 'folder/sub/cover.jpg';
    my $expected = 0;
    my $result   = LANraragi::Utils::Archive::is_apple_signature_like_path($input);

    is ( $result, $expected, "Valid JPG should not match apple signature" );
}

{
    my $input    = 'folder._cover.jpg';
    my $expected = 0;
    my $result   = LANraragi::Utils::Archive::is_apple_signature_like_path($input);

    is ( $result, $expected, "Valid JPG should not match apple signature 2" );
}

note('testing get_filelist on archive...');
{
    local $ENV{LRR_FORCE_DEBUG}     = 1;
    my $tmpdir                      = tempdir(CLEANUP => 1);
    my $tarpath                     = "$tmpdir/test.tar";

    my $tar                         = Archive::Tar->new;
    my $img_path                    = 'tests/samples/reader.jpg';
    my $img_data                    = path($img_path)->slurp;
    $tar->add_data('cover.jpg', $img_data);
    $tar->write($tarpath);
    my @files = LANraragi::Utils::Archive::get_filelist($tarpath, 'arcid-ok');

    is_deeply(\@files, ['cover.jpg'], 'get_filelist returns the image entry from tar');
}

note('testing is_ignored_path...');
{
    is ( LANraragi::Utils::Archive::is_ignored_path( 'thumb.webp', undef ), 0, "Undefined regex ignores nothing" );

    my $regex = qr/(?i)^thumb\.[^.\/]+$/;
    my %cases = (
        'thumb.webp'    => 1,
        'THUMB.JPG'     => 1,
        'sub/thumb.jpg' => 0,
        'thumbnail.jpg' => 0,
        '01.jpg'        => 0,
    );

    for my $input ( sort keys %cases ) {
        my $result = LANraragi::Utils::Archive::is_ignored_path( $input, $regex );
        is ( $result, $cases{$input}, "Ignored path check for '$input'" );
    }
}

note('testing get_filelist with Files to ignore...');
{
    local $ENV{LRR_FORCE_DEBUG}     = 1;
    my $tmpdir                      = tempdir(CLEANUP => 1);
    my $tarpath                     = "$tmpdir/test.tar";

    my $tar                         = Archive::Tar->new;
    my $img_data                    = path('tests/samples/reader.jpg')->slurp;
    $tar->add_data('01.jpg', $img_data);
    $tar->add_data('thumb.webp', $img_data);
    $tar->write($tarpath);

    {
        $ignoredfiles = '';
        my @files = LANraragi::Utils::Archive::get_filelist($tarpath, 'arcid-thumb');
        is_deeply(\@files, ['01.jpg', 'thumb.webp'], 'get_filelist keeps all images when Files to ignore is empty');
    }

    {
        $ignoredfiles = '(?i)^thumb\.[^./]+$';
        my @files = LANraragi::Utils::Archive::get_filelist($tarpath, 'arcid-thumb');
        is_deeply(\@files, ['01.jpg'], 'get_filelist skips images matching Files to ignore');
    }

    {
        $ignoredfiles = '(';
        my @files = LANraragi::Utils::Archive::get_filelist($tarpath, 'arcid-thumb');
        is_deeply(\@files, ['01.jpg', 'thumb.webp'], 'get_filelist ignores an invalid Files to ignore regex');
    }

    $ignoredfiles = '';
}

note('testing get_filelist on missing archive...');
{
    local $ENV{LRR_FORCE_DEBUG}     = 1;
    my $tmpdir                      = tempdir(CLEANUP => 1);
    my $missing                     = "$tmpdir/does_not_exist.zip";

    eval {
        LANraragi::Utils::Archive::get_filelist($missing, 'arcid-missing');
        1;
    };
    my $died = $@;

    ok($died, 'get_filelist died for missing archive');
    like($died, qr/Couldn't open archive/, 'error message mentions open failure');
}

package Test::EmptyArchivePath {
    use overload
      '""'     => sub { $_[0]->{path} },
      fallback => 1;

    sub new {
        my ( $class, $path ) = @_;
        return bless { path => $path }, $class;
    }
}

note('testing get_filelist on undef, empty string, and blessed empty path...');
{
    local $ENV{LRR_FORCE_DEBUG} = 1;

    my @cases = (
        [ 'undef',                   undef ],
        [ 'empty string',            '' ],
        [ 'blessed undef path',      Test::EmptyArchivePath->new(undef) ],
        [ 'blessed empty string',    Test::EmptyArchivePath->new('') ],
    );

    for my $case (@cases) {
        my ( $label, $input ) = @$case;
        my @warnings;
        local $SIG{__WARN__} = sub { push @warnings, @_ };

        eval {
            LANraragi::Utils::Archive::get_filelist( $input, "arcid-$label" );
            1;
        };
        my $died = $@;

        ok( $died, "get_filelist died for $label" );
        like( $died, qr/Couldn't open archive/, "get_filelist error for $label mentions open failure" );
        is( scalar( grep { /uninitialized/i } @warnings ), 0, "no uninitialized warning for $label" );
    }
}

note('testing extract_single_file and is_file_in_archive on invalid paths...');
{
    local $ENV{LRR_FORCE_DEBUG} = 1;
    my $tmpdir  = tempdir( CLEANUP => 1 );
    my $missing = "$tmpdir/does_not_exist.zip";

    my @cases = (
        [ 'undef',                undef ],
        [ 'empty string',         '' ],
        [ 'blessed undef path',   Test::EmptyArchivePath->new(undef) ],
        [ 'missing archive',      $missing ],
    );

    for my $case (@cases) {
        my ( $label, $input ) = @$case;
        my @warnings;
        local $SIG{__WARN__} = sub { push @warnings, @_ };

        eval {
            LANraragi::Utils::Archive::extract_single_file( $input, 'cover.jpg' );
            1;
        };
        my $died_extract = $@;
        ok( $died_extract, "extract_single_file died for $label" );
        like( $died_extract, qr/Couldn't open archive/, "extract_single_file error for $label mentions open failure" );

        eval {
            LANraragi::Utils::Archive::is_file_in_archive( $input, 'info.json' );
            1;
        };
        my $died_peek = $@;
        ok( $died_peek, "is_file_in_archive died for $label" );
        like( $died_peek, qr/Couldn't open archive/, "is_file_in_archive error for $label mentions open failure" );

        is( scalar( grep { /uninitialized/i } @warnings ), 0, "no uninitialized warning for extract/peek on $label" );
    }
}

note('testing get_filelist on missing, corrupt, and valid PDF...');
{
    local $ENV{LRR_FORCE_DEBUG} = 1;
    my $tmpdir      = tempdir( CLEANUP => 1 );
    my $missing_pdf = "$tmpdir/missing.pdf";
    my $corrupt_pdf = "$tmpdir/corrupt.pdf";
    path($corrupt_pdf)->spew("not a valid pdf");

    eval {
        LANraragi::Utils::Archive::get_filelist( $missing_pdf, 'arcid-missing-pdf' );
        1;
    };
    my $died_missing = $@;
    ok( $died_missing, 'get_filelist died for missing PDF' );
    like( $died_missing, qr/Couldn't open archive/, 'missing PDF fails at path validation before libvips' );

    eval {
        LANraragi::Utils::Archive::get_filelist( $corrupt_pdf, 'arcid-corrupt-pdf' );
        1;
    };
    my $died_corrupt = $@;
    ok( $died_corrupt, 'get_filelist died cleanly for corrupt PDF instead of crashing' );

  SKIP: {
        skip 'libvips is not installed', 2 unless LANraragi::Utils::Vips::is_vips_loaded();
        like( $died_corrupt, qr/Error creating image from file/, 'corrupt PDF reports libvips error cleanly' );
        my @pdf_pages = LANraragi::Utils::Archive::get_filelist( 'tests/samples/doc.pdf', 'arcid-doc-pdf' );
        is_deeply( \@pdf_pages, [ '1.jpg', '2.jpg', '3.jpg', '4.jpg' ], 'get_filelist returns pages for valid PDF' );
    }
}

note('testing extract_thumbnail on deleted/missing archive ID...');
{
    local $ENV{LRR_FORCE_DEBUG} = 1;
    my $tmpdir      = tempdir( CLEANUP => 1 );
    my $thumbdir    = "$tmpdir/thumb";
    my $id          = 'deadbeef00000000000000000000000000000000';
    my $quit_called = 0;

    my $mock_redis = Test::MockObject->new();
    $mock_redis->mock( 'hget', sub { return undef; } );
    $mock_redis->mock( 'quit', sub { $quit_called = 1; return 1; } );

    my $thumb_config_mock = Test::MockModule->new('LANraragi::Model::Config');
    $thumb_config_mock->mock( 'get_jxlthumbpages', sub { return 0; } );
    $thumb_config_mock->mock( 'get_redis',         sub { return $mock_redis; } );

    my @warnings;
    local $SIG{__WARN__} = sub { push @warnings, @_ };

    eval {
        LANraragi::Utils::Archive::extract_thumbnail( $thumbdir, $id, 0, 1, 1 );
        1;
    };
    my $died = $@;

    ok( $died, 'extract_thumbnail died for deleted/missing archive ID' );
    like( $died, qr/Couldn't open archive/, 'extract_thumbnail error mentions open failure' );
    ok( $quit_called, 'extract_thumbnail closed Redis connection before dying' );
    ok( !-d "$thumbdir/de", 'extract_thumbnail did not create empty thumb subfolder for missing archive' );
    is( scalar( grep { /uninitialized/i } @warnings ), 0, 'no uninitialized warning in extract_thumbnail' );
}

done_testing();
