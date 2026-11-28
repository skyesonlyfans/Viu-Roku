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
end sub

sub onPoster()
    m.poster.uri = m.top.posterUrl
end sub

sub onTitle()
    m.cellTitle.text = m.top.titleText
end sub
