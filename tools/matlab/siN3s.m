function [typeHeader, payload] = siN3s(P, pre, post, N, radius_mm)
%SIN3S Punkte, die mit einem Objekt aufleuchten (Magic N3s<k>), z. B. Synapsen.
%   [th, pl] = siN3s(P, pre, post, N, radius_mm)
%   P          [S x 3] Positionen in Metern (absolut in der Spatial Box)
%   pre        [S x 1] Objekt 1..N, dessen Aktivitaet (N3a) die Kugel leuchten laesst
%   post       [S x 1] zweites Objekt 1..N (bei Synapsen die empfangende Zelle), sonst = pre
%   N          Anzahl der Objekte
%   radius_mm  Kugelradius in Millimetern (Standard 12)
    if nargin < 5, radius_mm = 12; end
    S = size(P, 1);
    typeHeader = typecast(uint32([S, N, radius_mm]), 'uint8');
    payload = [typecast(single(reshape(double(P).', 1, [])), 'uint8'), ...
               typecast(single(pre(:).' - 1), 'uint8'), typecast(single(post(:).' - 1), 'uint8')];
end
