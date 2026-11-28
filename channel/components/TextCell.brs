' TextCell - a text-only tile (category names) for the hand-built
' grids. Same contract as PosterCell: the owning screen creates
' it and sets titleText directly.

sub init()
    m.cellTitle = m.top.FindNode("cellTitle")
end sub

sub onTitle()
    m.cellTitle.text = m.top.titleText
end sub
