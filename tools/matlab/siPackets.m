function pkts = siPackets(magic, session, frame, box, typeHeader, payload)
%SIPACKETS Zerlegt ein Frame in UDP-Datagramme (Protokoll v2 von Spatial Insights).
%   pkts = siPackets(magic, session, frame, box, typeHeader, payload)
%   magic      4 Zeichen, z. B. 'N3a0'
%   session    uint32, fuer alle Frames eines Laufs gleich (z. B. randi(2^32-1))
%   frame      aufsteigende Frame-ID je Magic (gleiche ID = Wiederholung, fuellt Luecken)
%   box        [xmin xmax ymin ymax zmin zmax] in Metern
%   typeHeader uint8-Zeile (Typ-Header des Magics, z. B. aus siN3a)
%   payload    uint8-Zeile (Nutzdaten)
%   pkts       Zellarray von uint8-Zeilen, jedes hoechstens 65000 Byte. Jedes Datagramm
%              traegt den vollen Kopf (44 Byte gemeinsam + Typ-Header) und ein Stueck Nutzdaten.
%   Senden (MATLAB):  u = udpport;  for i = 1:numel(pkts), write(u, pkts{i}, "uint8", "127.0.0.1", 4242); end
    maxDatagram = 65000;
    typeHeader = uint8(typeHeader(:).');
    payload = uint8(payload(:).');
    step = maxDatagram - 44 - numel(typeHeader);
    count = max(1, ceil(numel(payload) / step));
    pkts = cell(1, count);
    for i = 0:count - 1
        head = [uint8(magic(1:4)), typecast(uint32([session, frame, i, count]), 'uint8'), ...
                typecast(single(box(:).'), 'uint8'), typeHeader];
        chunk = payload(i * step + 1:min((i + 1) * step, numel(payload)));
        pkts{i + 1} = [head, chunk];
    end
end
