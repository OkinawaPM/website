use HTML::Parser ();
use URI ();

sub site_url_for {
    my ($site_url, $path) = @_;
    $path =~ s{^/(?!/)}{};
    return URI->new_abs($path, $site_url)->as_string;
}

sub og_image_url {
    my ($site_url, $image_path) = @_;
    return site_url_for($site_url, $image_path || '/static/images/okinawapm.png');
}

sub archive_years {
    my ($entries) = @_;
    my @groups;
    for my $entry (@$entries) {
        my $published = $entry->published_at;
        my $year = $published->strftime('%Y');
        push @groups, { year => $year, entries => [] }
            if !@groups || $groups[-1]{year} ne $year;
        push @{ $groups[-1]{entries} }, {
            date => $published->strftime('%Y-%m-%d'),
            month_day => $published->strftime('%m/%d'),
            path => $entry->site_path,
            title => $entry->title,
        };
    }
    return \@groups;
}

sub autolink {
    my ($html) = @_;
    return '' unless defined $html;

    my %skip_tag = map { $_ => 1 } qw(a code pre script style textarea);
    my $skip_depth = 0;
    my $out = '';

    my $p = HTML::Parser->new(
        api_version => 3,
        start_h => [sub {
            my ($tag, $text) = @_;
            $skip_depth++ if $skip_tag{lc $tag};
            $out .= $text;
        }, 'tagname, text'],
        end_h => [sub {
            my ($tag, $text) = @_;
            $skip_depth-- if $skip_tag{lc $tag} && $skip_depth > 0;
            $out .= $text;
        }, 'tagname, text'],
        text_h => [sub {
            my ($text) = @_;
            if ($skip_depth == 0) {
                $text =~ s{(https?://(?:(?!&(?:quot|apos|lt|gt|#3[49]|#x2[27]);)[A-Za-z0-9\-._~:/?#\[\]\@!\$&'()*+,;=%])+)}{
                    my $url = $1;
                    my $trail = '';
                    while ($url =~ s/([.,;:!?)])$//) {
                        my $ch = $1;
                        if ($ch eq ';' && $url =~ /&(?:amp|[A-Za-z0-9#]+)$/) {
                            $url .= $ch;
                            last;
                        }
                        if ($ch eq ')' && (() = $url =~ /\(/g) > (() = $url =~ /\)/g)) {
                            $url .= $ch;
                            last;
                        }
                        $trail = $ch . $trail;
                    }
                    qq{<a href="$url">$url</a>$trail};
                }ge;
            }
            $out .= $text;
        }, 'text'],
        default_h => [sub {
            my ($text) = @_;
            $out .= $text;
        }, 'text'],
    );
    $p->parse($html);
    $p->eof;
    return $out;
}

1;
