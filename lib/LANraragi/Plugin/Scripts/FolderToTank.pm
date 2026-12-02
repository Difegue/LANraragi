package LANraragi::Plugin::Scripts::FolderToTank;

use strict;
use warnings;
use File::Find;
use File::Basename;
use Data::Dumper;
use JSON::PP qw(decode_json encode_json);

use LANraragi::Utils::Logging qw(get_logger);
use LANraragi::Utils::Generic qw(is_archive);
use LANraragi::Utils::Database qw(compute_id check_tank_existence);
use LANraragi::Model::Tankoubon;

#Meta-information about your plugin.
sub plugin_info {

    return (
        #Standard metadata
        name      => "Subfolders to Tankoubons",
        type      => "script",
        namespace => "fldr2tnk",
        author    => "DrkEfron",
        version   => "1.0",
        icon =>
          "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAAXNSR0IArs4c6QAAAuJJREFUOI3FlE1sVFUUx3/nvVdaSqd0sAmElDYopOWjsKiEnYkLowU2uMGw0ajBhS5oqAtwo3FTaIQNCz7CBldEE01M+AglJMACUyBQrI6iQ2groNNxpjPz5n3MnXddvOnrfACNK09yk/fuved3//933j3wf8Thw6O6q6tHd3X16FOnTusX7ZW7I7H0kuUrV6hCtmHxt7UnOXHiDInEJAAzM49kscMtw2xesWHfKOTGASNa+GnmHfYP7gSgr28TY2PnF4UBWAD88Tlk7kFVyuDbX0ew43vzU/6bnc+12vnqx4OrX//i4gIQXS2uJkZGvqRXD3Q/V9LKXdjmSxcmjq7ahi6vtRazMKAHGua8oolbsHDyFk7iF4r/3IOyGl9QKI1u+vo2kUhMsmZ3T8Pa5c+E5vYYzbFWWkQTW23R+XKc+9/+eKUB+MbBHZWqhpW9MGSjtdDes57OzRtZ2hFD4tshcEAVkHIeVIapse8wDPNQxbKBDuDhxHKODd5myZ44698dBTQgUbEkex0CFzJXIfDC58CDwCP3Z1ZtPpAaD4FWnJIv2Nkm+j85AroE/jRoHwI/SgoBbt27h+54DS3je0VEh7VtimOnm2mKxRcguhpUDXvGUDb9bd3fh14rCtNPWuh9/6s6RfWq6mEetG0le/cb5KPbpajKActwChaIVNR5ddAqeLkCmt9TLjCbzEVFtQDstENTW0c4M58cJbiNsPmxtBs7eQ03p87VANP3J+n94CjiPKj76N4z7M4f6IPKk35YAFMORUCzpRU3/VdoV82BytUm+jMQlEArlBJmEyncORdnroTypxCRt7YMp5IRUBVzv/cPnV0n+VshyH8MgYuycyjHJjPt4GbyONki5VIAItfQnBeTG62YD1458DTF8EJXscSw1lEu4s0m8TJ/k/o5iZuZIygHlb+ZHwzkUoC+2T+cuiNSd08/re1qMjFa25YM5D0xjVtGe8fUhg9/zfMf41+ZdKPYI8TqHgAAAABJRU5ErkJggg==",
        description =>
          "Scan your local Folder and automatically create Tankoubons for each subfolder.<br>Sorts content by filenames, so you can have whichever directory structure, as long as filenames are alphabetically ordered.<br>It only works with folders inside a named 'local' folder at the root level of the content folder",
    );

}

# Mandatory function to be implemented by your script
sub run_script {
    shift;
    my $lrr_info = shift;
    my $logger = get_logger( "Folder2Tank", "plugins" );
    my $userdir = LANraragi::Model::Config->get_userdir . "/local";

    my %subfolders;
    my %folder_json;
    my %tanks = (
        created_tanks => [],
        updated_tanks => []
    );
    my $dirname;

    # Walk through content folder and find all subfolders with files in them
    find(
        {   wanted => sub {
                return if $File::Find::dir eq $userdir;    # Direct children of the content dir are excluded

                # Remove content folder from path
                $dirname = substr( $File::Find::dir, length($userdir) + 1 );

                # Get first subfolder
                $dirname = ( split( '/', $dirname ) )[0];

                # Load file.json only from the main folder
                if (
                    $_ =~ m{/LRR\.json$}
                    && $File::Find::dir eq "$userdir/$dirname"
                ) {
                    $folder_json{$dirname} = load_json($_);
                }

                if ( is_archive($_) ) {
                    unless ( exists( $subfolders{$dirname} ) ) {
                        $subfolders{$dirname} = [];    # Create array in hash for this folder
                    }
                    push @{ $subfolders{$dirname} }, $_;
                }
            },
            no_chdir    => 1,
            follow_fast => 1
        },
        $userdir
    );

    $logger->info( "Find routine results: " . Dumper %subfolders );

    # For each subfolder with file, create a tank bearing its name and containing all its files
    my $lrr_json;
    my $tank_id;
    my @archives;
    for my $folder ( keys %subfolders ) {
        # Load an existent Tank from an LRR.json, or create a new one
        unless ( exists( $folder_json{$folder} ) ) {
            $tank_id = LANraragi::Model::Tankoubon::create_tankoubon( $folder, "" );
            $lrr_json = {
                tank_id => $tank_id
            };
            write_json( $userdir.'/'.$folder.'/LRR.json', $lrr_json );
            push @{ $tanks{created_tanks} }, $tank_id;
        } else {
            $tank_id = $folder_json{$folder}{"tank_id"};
            if ( check_tank_existence( $tank_id ) ) {
                push @{ $tanks{updated_tanks} }, $tank_id;
            } else {
                $logger->info("Tank deleted. Regenerating...");

                unlink "$userdir/$folder/LRR.json"
                    or die "Cannot delete LRR.json: $!";
                $tank_id = LANraragi::Model::Tankoubon::create_tankoubon($folder, "");
                $lrr_json = {
                    tank_id => $tank_id
                };
                write_json( $userdir.'/'.$folder.'/LRR.json', $lrr_json );
                push @{ $tanks{created_tanks} }, $tank_id;
            }
        }

        # Order the files alphabetically
        @{ $subfolders{$folder} } = sort { lc(basename($a)) cmp lc(basename($b)) } @{ $subfolders{$folder} };

        # Update the Tank with update_archive_list so we don't have to worry about adding/removing archives
        @archives = ();

        for my $file ( @{ $subfolders{$folder} } ) {
            eval {
                my $id = compute_id($file) || next;
                push @archives, $id;
            };
        }

        my $data = {};
        $data->{"archives"} = \@archives;

        LANraragi::Model::Tankoubon::update_archive_list( $tank_id, $data );
    }

    return ( created_tanks => \%tanks );

}

sub load_json {
    my ($path) = @_;

    open(my $fh, '<:encoding(UTF-8)', $path)
        or die "Cannot open '$path': $!";

    local $/;
    my $json = <$fh>;

    close($fh);

    return decode_json($json);
}

sub write_json {
    my ($path, $data) = @_;

    open(my $fh, '>:encoding(UTF-8)', $path)
        or die "Cannot open '$path': $!";

    print {$fh} encode_json($data);

    close($fh)
        or die "Cannot close '$path': $!";

    return 1;
}

sub sort_archives {
    my ($archives) = @_;

    return [ sort { lc($a) cmp lc($b) } @$archives ];
}

1;
