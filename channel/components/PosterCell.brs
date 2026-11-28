' PosterCell - one poster + title tile for the hand-built poster
' walls (Home / Grid screens). Deliberately NOT a list item
' component: the screens create cells themselves and set these
' fields directly, so rendering never depends on a framework
' content-delivery contract. The tile and title are static
' children - even if a cover image fails to load, the cell and
' its title are on screen.

sub init()
    m.poster = m.top.FindNode("poster")
    m.cellTitle = m.top.FindNode("cellTitle")
    m.progTrack = m.top.FindNode("progTrack")
    m.progFill = m.top.FindNode("progFill")
end sub

sub onPoster()
    m.poster.uri = m.top.posterUrl
end sub

sub onTitle()
    m.cellTitle.text = m.top.titleText
end sub

' Resume bar (build 00024): the screens hand over the
' ResumeFraction of the item (0 = nothing to resume). The
' bar exists only for a genuinely in-progress title: the
' fraction's own edges (no data, finished) already read 0,
' and a sliver under 1% or over 99% would paint noise, so
' those hide it too.
sub onProgress()
    f = m.top.progress
    if f <= 0.01 or f >= 0.99 then
        m.progTrack.visible = false
        m.progFill.visible = false
        return
    end if
    w = Int(166 * f)
    if w < 2 then w = 2
    m.progFill.width = w
    m.progTrack.visible = true
    m.progFill.visible = true
end sub
