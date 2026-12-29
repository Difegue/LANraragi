package LANraragi::Plugin::Scripts::FolderToTank;

use strict;
use warnings;

use Mojo::DOM;

use File::Find;
use File::Basename;
use Data::Dumper;
use JSON::PP qw(decode_json encode_json);
use Digest::SHA qw(sha256_hex);

use LANraragi::Utils::Logging qw(get_logger);
use LANraragi::Utils::Generic qw(is_archive);
use LANraragi::Utils::Database qw(compute_id check_tank_existence);
use LANraragi::Model::Tankoubon;
use LANraragi::Utils::Archive qw(is_file_in_archive extract_file_from_archive);
use LANraragi::Utils::String  qw(trim);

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
        parameters => [
            { type => "bool", desc => "Check for ComicInfo.xml inside files(Only the first incidence gets used)" },
            { type => "bool", desc => "Skip unmodified folders from previous runs" },
        ]
    );

}

# Mandatory function to be implemented by your script
sub run_script {
    shift;
    my $lrr_info = shift;
    my ( $check_comic_info, $skip_unmodified ) = @_;
    my $logger = get_logger( "Folder2Tank", "plugins" );
    my $userdir = LANraragi::Model::Config->get_userdir . "/local";

    my ( %folder_json, %subfolders, %fingerprints, %structure );
    my %tanks = (
        created_tanks   => 0,
        updated_tanks   => 0,
        skipped         => 0
    );
    my $dirname;
    my %comicinfo = ();
    my $path_in_archive;

    # Walk through content folder and find all subfolders with files in them
    find(
        {   wanted => sub {
                return if $File::Find::dir eq $userdir;    # Direct children of the content dir are excluded

                # Remove content folder from path
                $dirname = substr( $File::Find::dir, length($userdir) + 1 );

                # Get first subfolder
                $dirname = ( split( '/', $dirname ) )[0];

                # Load LRR.json only from the main folder
                if (
                    $_ =~ m{/LRR\.json$}
                    && $File::Find::dir eq "$userdir/$dirname"
                ) {
                    $folder_json{$dirname} = load_json($_);
                }

                if ( is_archive($_) ) {
                    # Build file tree for fingerprint creation
                    my $relative_path = substr(
                        $_,
                        length("$userdir/$dirname") + 1
                    );
                    my $size = -s $_;
                    push @{ $structure{$dirname} }, "$relative_path:$size";

                    # Add to folder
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

    $logger->info( "Find routine results: " . Dumper %structure );

    # For each subfolder with files, create a tank bearing its name and containing all its files
    my ( $lrr_json, $tank_id, $write_json_step, $current_fingerprint, $updated );
    my @archives;
    for my $folder ( keys %subfolders ) {
        %comicinfo = ();
        $write_json_step = 0;
        $current_fingerprint = "";
        $updated = 0;
        # Generate fingerprint
        my @paths = sort @{ $structure{$folder} };
        my $structure = join( "\n", @paths );
        $fingerprints{$folder} = sha256_hex($structure);

        # Load an existent Tank from an LRR.json, or create a new one
        unless ( exists( $folder_json{$folder} ) ) {
            $tank_id = LANraragi::Model::Tankoubon::create_tankoubon( $folder, "" );
            $write_json_step = 1;
        } else {
            $tank_id = $folder_json{$folder}{"tank_id"};
            $current_fingerprint = $folder_json{$folder}{"fingerprint"} // "";
            if ( $current_fingerprint eq "" ) {
                $write_json_step = 1;
            }
            if ( check_tank_existence( $tank_id ) ) {
                $updated = 1;
            } else {
                $logger->info("Tank deleted. Regenerating...");

                unlink "$userdir/$folder/LRR.json"
                    or die "Cannot delete LRR.json: $!";
                $tank_id = LANraragi::Model::Tankoubon::create_tankoubon($folder, "");
                $write_json_step = 1;
            }
        }
        
        # Check fingerprint
        if ( 
            $skip_unmodified 
            && ( 
                $fingerprints{$folder} eq $current_fingerprint 
                && !$write_json_step 
            ) 
        ) {
            $tanks{skipped}++;
            next;
        } elsif ( $fingerprints{$folder} ne $current_fingerprint ) {
            $write_json_step = 1;
        }

        if ( $write_json_step ) {
            $lrr_json = {
                tank_id     => $tank_id,
                fingerprint => $fingerprints{$folder}
            };
            write_json( $userdir.'/'.$folder.'/LRR.json', $lrr_json );
        }

        if ( $updated ) {
            $tanks{updated_tanks}++;
        } else {
            $tanks{created_tanks}++;
        }

        # Sort the files alphabetically
        @{ $subfolders{$folder} } = sort { lc(basename($a)) cmp lc(basename($b)) } @{ $subfolders{$folder} };

        # Fill Tankoubon content
        @archives = ();

        for my $file ( @{ $subfolders{$folder} } ) {
            if ( !%comicinfo && $check_comic_info ) {
                $path_in_archive = is_file_in_archive( $file, "ComicInfo.xml" );
                if ( $path_in_archive ) {
                    %comicinfo = parse_comicinfo( $file, $path_in_archive, $logger );
                    my $metadata = {
                        metadata => {
                            tags => $comicinfo{"tags"}
                        }
                    };
                    LANraragi::Model::Tankoubon::update_metadata( $tank_id, $metadata );
                }
            }
            eval {
                my $id = compute_id($file) || next;
                push @archives, $id;
            };
        }

        my $data = {};
        $data->{"archives"} = \@archives;
        
        # Update the Tank with update_archive_list so we don't have to worry about adding/removing archives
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

# Took it from the ComicInfo plugin, probably a good idea to extract these functions to Utils if this goes forward
sub parse_comicinfo {
    my ($file, $path_in_archive, $logger ) = @_;
    my $filepath = extract_file_from_archive( $file, $path_in_archive );

    #Read file into string
    my $stringxml = "";
    open( my $fh, '<:encoding(UTF-8)', $filepath )
      or die "Could not open $filepath!\n";
    while ( my $line = <$fh> ) {
        chomp $line;
        $stringxml .= $line;
    }

    #Parse file into DOM object and extract tags
    my $genre;
    my $calibretags;
    my $group;
    my $url;
    my $artist;
    my $lang;
    my $title;
    my $series;
    my $character;
    my $publisher;

    my $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('Genre');
    if ( defined $result ) {
        $genre = $result->text;
    }
    $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('Tags');
    if ( defined $result ) {
        $calibretags = $result->text;
    }
    $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('Characters');
    if ( defined $result ) {
        $character = $result->text;
    }
    $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('Web');
    if ( defined $result ) {
        $url = $result->text;
    }
    $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('Writer');
    if ( defined $result ) {
        $group = $result->text;
    }
    $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('Penciller');
    if ( defined $result ) {
        $artist = $result->text;
    }
    $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('LanguageISO');
    if ( defined $result ) {
        $lang = $result->text;
    }
    $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('Title');
    if ( defined $result ) {
        $title = $result->text;
    }
    $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('Series');
    if ( defined $result ) {
        $series = $result->text;
    }
    $result = Mojo::DOM->new->xml(1)->parse($stringxml)->at('Publisher');
    if ( defined $result ) {
        $publisher = $result->text;
    }

    #Delete local file
    unlink $filepath;

    #Add prefix and concatenate
    my @found_tags;
    @found_tags = try_add_tags( \@found_tags, "group:",  $group );
    @found_tags = try_add_tags( \@found_tags, "artist:", $artist );
    @found_tags = try_add_tags( \@found_tags, "source:", $url );
    @found_tags = try_add_tags( \@found_tags, "series:", $series );
    @found_tags = try_add_tags( \@found_tags, "character:", $character );
    @found_tags = try_add_tags( \@found_tags, "publisher:", $publisher );
    push( @found_tags, "language:" . $lang ) unless !$lang;
    my @genres = split( ',', $genre // "" );

    if ($calibretags) {
        push @genres, split( ',', $calibretags );
    }
    foreach my $genre_tag (@genres) {
        push( @found_tags, trim($genre_tag) );
    }
    my $tags = join( ", ", @found_tags );

    $logger->info("Sending the following tags to LRR: $tags");
    return ( tags => $tags, title => $title );
}

sub try_add_tags {
    my @found_tags = @{ $_[0] };
    my $prefix     = $_[1];
    my $tags       = $_[2] // "";

    my @tags_array = split( ',', $tags );

    foreach my $tag (@tags_array) {
        push( @found_tags, $prefix . trim($tag) );
    }
    return @found_tags;
}

1;
