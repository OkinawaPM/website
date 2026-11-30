use Digest::SHA qw(sha256_hex);
use HTML::Parser ();
use Path::Tiny ();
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

sub blog_css_url {
    my ($base_dir) = @_;
    my $blog_css_file = Path::Tiny::path($base_dir, 'share', 'static', 'blog.css');
    my $version = substr(sha256_hex($blog_css_file->slurp_raw), 0, 12);
    return "/static/blog.css?v=$version";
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

# Preserve the article's archived text and links without fetching a live post.
# HTML::Parser locates whole elements; untouched markup stays byte-for-byte
# identical, including escaped examples of an embed in code blocks.
sub static_tweet_cards {
    my ($html) = @_;
    return '' unless defined $html;

    my @replacements;
    my $capture;
    HTML::Parser->new(
        api_version => 3,
        start_h => [sub {
            my ($tag, $attrs, $offset, $length) = @_;
            if ($capture) {
                $capture->{depth}++ if $capture->{tag} eq $tag;
                return;
            }
            my $is_tweet = $tag eq 'blockquote'
                && grep { $_ eq 'twitter-tweet' } split /\s+/, ($attrs->{class} // '');
            my $is_widget = $tag eq 'script'
                && ($attrs->{src} // '') =~ m{\A(?:https?:)?//platform\.(?:twitter|x)\.com/widgets\.js(?:[?#].*)?\z}i;
            return unless $is_tweet || $is_widget;
            $capture = {
                tag => $tag, depth => 1, start => $offset, body_start => $offset + $length,
            };
        }, 'tagname, attr, offset, length'],
        end_h => [sub {
            my ($tag, $offset, $length) = @_;
            return unless $capture && $capture->{tag} eq $tag;
            return if --$capture->{depth};
            my $replacement = '';
            if ($tag eq 'blockquote') {
                my $inner = substr($html, $capture->{body_start}, $offset - $capture->{body_start});
                # Twitter's archived snippet puts the byline and status link
                # after the final paragraph. Keep unfamiliar snippets intact.
                my ($body, $credit) = $inner =~ m{\A(\s*<p\b.*</p>)(.*)\z}is;
                $body //= $inner;
                $replacement = qq{<figure class="tweet-card">\n}
                    . qq{<div class="tweet-card-label">X / Twitter</div>\n}
                    . qq{<blockquote>$body</blockquote>\n};
                $replacement .= qq{<figcaption class="tweet-card-attribution">$credit</figcaption>\n}
                    if defined $credit && $credit =~ /\S/;
                $replacement .= '</figure>';
            }
            push @replacements, [$capture->{start}, $offset + $length - $capture->{start}, $replacement];
            undef $capture;
        }, 'tagname, offset, length'],
    )->parse($html)->eof;

    for my $range (reverse @replacements) {
        substr($html, $range->[0], $range->[1], $range->[2]);
    }
    return $html;
}

sub render_article_html {
    my ($html) = @_;
    return static_tweet_cards(autolink($html));
}

1;
