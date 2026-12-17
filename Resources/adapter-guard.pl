#!/usr/bin/perl
# Runs a command and stops it when NotchIsland goes away.
#
# NotchIsland holds the write end of this process's stdin. The kernel closes it when the app
# exits for any reason (Quit, crash, kill -9), and reading stdin then returns end-of-file:
# that is when the command is stopped. It is also stopped when this process is terminated,
# and this process exits with the command's status when the command ends on its own.
#
# Usage: adapter-guard.pl command [argument ...]
use strict;
use warnings;
use POSIX ();

@ARGV or die "usage: adapter-guard.pl command [argument ...]\n";

my $child = fork();
defined $child or die "adapter-guard: fork failed\n";
if ($child == 0) {
    exec { $ARGV[0] } @ARGV;
    POSIX::_exit(127);
}

sub stop_child {
    $SIG{CHLD} = 'DEFAULT';
    kill 'TERM', $child;
    waitpid($child, 0);
    exit 0;
}

$SIG{TERM} = $SIG{INT} = $SIG{HUP} = \&stop_child;
sub exit_if_child_ended {
    return unless waitpid($child, POSIX::WNOHANG()) == $child;
    # _exit, not exit: called from the handler below, a plain exit would end with the $?
    # that the handler's `local` puts back.
    POSIX::_exit(POSIX::WIFEXITED($?) ? POSIX::WEXITSTATUS($?) : 1);
}

# `local`: the handler can run right after the check below has reaped the command, and must
# not overwrite the status that check is about to read.
$SIG{CHLD} = sub {
    local ($?, $!);
    exit_if_child_ended();
};
# A command that ends at once (a failed exec, say) can do so before the handler above is in
# place; its signal is then lost, so look once by hand.
exit_if_child_ended();

my $buffer;
while (1) {
    my $read = sysread(STDIN, $buffer, 512);
    last if defined $read && $read == 0;     # the app went away
    last if !defined $read && !$!{EINTR};   # stdin is unusable: treat it the same way
}
stop_child();
