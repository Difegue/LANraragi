use strict;
use warnings;
use utf8;

use Cwd qw(getcwd);

use Test::More;
use Test::MockObject;

my $cwd = getcwd();
require "$cwd/tests/mocks.pl";
setup_redis_mock();

my $PKG = 'LANraragi::Utils::Plugins';

require_ok($PKG);
use_ok( $PKG, qw(infer_plugin_origin ) );

note('infer_plugin_origin returns "builtin" when no installed_path is recorded');
{
    my $redis_mock = Test::MockObject->new();
    $redis_mock->mock( 'hexists' => sub { return 0; } );

    my $origin = LANraragi::Utils::Plugins::infer_plugin_origin( 'LRR_PLUGIN_SOMEPLUGIN', $redis_mock );

    is( $origin, 'builtin', 'defaults to builtin' );
}

note('infer_plugin_origin returns "managed" for a Plugin/Managed/ install path');
{
    my $redis_mock = Test::MockObject->new();
    $redis_mock->mock( 'hexists' => sub { return 1; } );
    $redis_mock->mock( 'hget'    => sub { return 'lib/LANraragi/Plugin/Managed/download/somereg_someplugin.pm'; } );

    my $origin = LANraragi::Utils::Plugins::infer_plugin_origin( 'LRR_PLUGIN_SOMEPLUGIN', $redis_mock );

    is( $origin, 'managed', 'recognized as managed' );
}

note('infer_plugin_origin returns "sideloaded" for a Plugin/Sideloaded/ install path');
{
    my $redis_mock = Test::MockObject->new();
    $redis_mock->mock( 'hexists' => sub { return 1; } );
    $redis_mock->mock( 'hget'    => sub { return 'lib/LANraragi/Plugin/Sideloaded/somesideloaded.pm'; } );

    my $origin = LANraragi::Utils::Plugins::infer_plugin_origin( 'LRR_PLUGIN_SOMEPLUGIN', $redis_mock );

    is( $origin, 'sideloaded', 'recognized as sideloaded' );
}

note('infer_plugin_origin returns "builtin" when installed_path is recorded but empty');
{
    my $redis_mock = Test::MockObject->new();
    $redis_mock->mock( 'hexists' => sub { return 1; } );
    $redis_mock->mock( 'hget'    => sub { return ''; } );

    my $origin = LANraragi::Utils::Plugins::infer_plugin_origin( 'LRR_PLUGIN_SOMEPLUGIN', $redis_mock );

    is( $origin, 'builtin', 'defaults to builtin for empty path' );
}

note('infer_plugin_origin returns "builtin" for a core install path (not Managed/Sideloaded)');
{
    my $redis_mock = Test::MockObject->new();
    $redis_mock->mock( 'hexists' => sub { return 1; } );
    $redis_mock->mock( 'hget'    => sub { return 'lib/LANraragi/Plugin/Metadata/jej.pm'; } );

    my $origin = LANraragi::Utils::Plugins::infer_plugin_origin( 'LRR_PLUGIN_CORE', $redis_mock );

    is( $origin, 'builtin', 'core plugin path recognized as builtin' );
}

note('sort_plugins_by_order applies a saved metadata plugin order');
{
    my @plugins = ( { namespace => 'alpha' }, { namespace => 'beta' }, { namespace => 'regexplugin' }, { namespace => 'gamma' }, );

    my @ordered = LANraragi::Utils::Plugins::sort_plugins_by_order( \@plugins, [ 'gamma', 'regexplugin', 'alpha' ], );

    is_deeply(
        [ map { $_->{namespace} } @ordered ],
        [ 'gamma', 'regexplugin', 'alpha', 'beta' ],
        'saved plugins are ordered first and unknown plugins retain their original position',
    );
}

note('sort_plugins_by_order ignores duplicate saved namespaces');
{
    my @plugins = ( { namespace => 'alpha' }, { namespace => 'beta' }, );

    my @ordered = LANraragi::Utils::Plugins::sort_plugins_by_order( \@plugins, [ 'beta', 'beta', 'alpha' ], );

    is_deeply( [ map { $_->{namespace} } @ordered ], [ 'beta', 'alpha' ], 'the first saved position wins', );
}

done_testing();
