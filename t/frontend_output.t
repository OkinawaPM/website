use strict;
use warnings;
use Test::More;
use Path::Tiny;
use HTML::Parser;

my $base = $ENV{PREVIEW_BASE_PATH} or die 'PREVIEW_BASE_PATH is required';
$base =~ s{/$}{};
$base = "/$base" unless $base =~ m{^/};

sub elements {
    my ($file) = @_;
    my @elements;
    HTML::Parser->new(
        api_version => 3,
        start_h => [sub {
            my ($tag, $attr) = @_;
            push @elements, { tag => $tag, %$attr };
        }, 'tagname, attr'],
    )->parse(path($file)->slurp_utf8)->eof;
    return \@elements;
}

for my $page (qw(index.html entry/20170617.html)) {
    my $elements = elements("blog/$page");
    my @scripts = map { $_->{src} }
        grep { $_->{tag} eq 'script' && ($_->{src} // '') =~ m{^/(?!/)} } @$elements;
    is_deeply(
        \@scripts,
        ["$base/static/js/jquery.min.js", "$base/static/js/bootstrap.bundle.min.js"],
        "$page loads the local frontend libraries from the preview path",
    );
}

my $home = elements('blog/index.html');
my ($home_pager) = path('blog/index.html')->slurp_utf8 =~ m{<ul class="pager">(.*?)</ul>}s;
like($home_pager, qr{<a href="\Q$base\E/entry/[^\"]+">Previous</a>}, 'home links to the previous entry');
like($home_pager, qr{<span aria-disabled="true">Next</span>}, 'home shows Next as disabled at the newest entry');
my ($toggle) = grep { ($_->{'data-bs-toggle'} // '') eq 'collapse' } @$home;
ok($toggle, 'sidebar has a collapse control');
is($toggle->{'aria-expanded'}, 'false', 'sidebar is initially collapsed');
is($toggle->{'data-bs-target'}, '#okinawa-about', 'control points to sidebar content');
my ($content) = grep { ($_->{id} // '') eq 'okinawa-about' } @$home;
like($content->{class}, qr/\bcollapse\b/, 'sidebar content is collapsible');

for my $asset (qw(css/bootstrap.min.css js/bootstrap.bundle.min.js js/jquery.min.js)) {
    ok(-s "blog/static/$asset", "$asset is present in the generated site");
}

my $member = elements('blog/members/adokoy001/index.html');
ok(
    scalar(grep { ($_->{href} // '') eq "$base/static/css/bootstrap.min.css" } @$member),
    'member page uses the same preview stylesheet',
);

done_testing;
