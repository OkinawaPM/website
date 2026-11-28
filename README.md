Okinawa.pm Webサイトビルドツール
======================================================

環境構築
--------

    $ git clone git@github.com:OkinawaPM/website.git --recursive
    $ cd website
    $ git submodule update --init
    $ git submodule foreach git checkout master
    $ cpm install

`cpm` が未インストールの場合は以下で取得できます。

    $ curl -fsSL https://raw.githubusercontent.com/skaji/cpm/main/cpm -o /usr/local/bin/cpm && chmod +x /usr/local/bin/cpm


タスク一覧
--------

    $ PERL5LIB="$PWD/local/lib/perl5" PATH="$PWD/local/bin:$PATH" daiku -T

記事の確認
--------

    $ git add article/entry/someday.md
    $ git commit -m 何かしらのコミットメッセージ
    $ PERL5LIB="$PWD/local/lib/perl5" PATH="$PWD/local/bin:$PATH" daiku site:build    # サイトをビルド
    $ PERL5LIB="$PWD/local/lib/perl5" PATH="$PWD/local/bin:$PATH" daiku site:preview  # ビルドしたサイトを表示

これは少し違うなと感じた場合
    
    $ git reset 'HEAD^'

を行うことで直前のコミットを取消せます！
