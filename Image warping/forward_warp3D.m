function [Iwarped, im_warp_calc_time] = forward_warp3D(I, u, warp_par)
% forward_warp3D warps forward the 3D image I according to the displacement field u
% using a kernel described in warp_par
%
% Precision :
% u(y,x,z,1) is the x-value of the optical flow and coordinates (x,y,z)
% u(y,x,z,2) is the y-value of the optical flow and coordinates (x,y,z)
% u(y,x,z,3) is the z-value of the optical flow and coordinates (x,y,z)
%
% Author : Pohl Michel
% Date : August 31st, 2020
% Version : v1.0
% License : 3-clause BSD License

    fprintf('Forward warping the optical flow \n');

    [W, L, H] = size(I);
    Iwarped = zeros(W, L, H, 'single');
    ksum = zeros(W, L, H, 'single'); % auxiliary coefficient 
    K = kernel_function3D(warp_par); 
    d = warp_par.filter_dim; % d : half size of the square filter
    [X,Y,Z] = meshgrid(1:(2*d));
    % Limit a batch to 64 slices and 65536 weights (or one larger kernel).
    batch_size = max(1, min(64, floor(65536 / (2*d)^3)));
    use_matrix = warp_par.kernel_appl_meth == 1;
    uniform = warp_par.kernel_idx == 2;
    tic
    if use_matrix && uniform
        Kloc = K(0, 0, 0);
        weights = Kloc(Y, X, Z);
    end

    for x_org = 1:L
        for y_org = 1:W
            for first = 1:batch_size:H
                slices = first:min(first + batch_size - 1, H);
                x_tip = x_org + reshape(u(y_org,x_org,slices,1), 1, []);
                y_tip = y_org + reshape(u(y_org,x_org,slices,2), 1, []);
                z_tip = slices + reshape(u(y_org,x_org,slices,3), 1, []);
                Ex = floor(x_tip);
                Ey = floor(y_tip);
                Ez = floor(z_tip);
                x_m = max(1, Ex - d + 1);
                x_M = min(L, Ex + d);
                y_m = max(1, Ey - d + 1);
                y_M = min(W, Ey + d);
                z_m = max(1, Ez - d + 1);
                z_M = min(H, Ez + d);
                active = find(x_m <= x_M & y_m <= y_M & z_m <= z_M);
                if isempty(active)
                    continue;
                end

                if use_matrix && ~uniform
                    % Use the fourth dimension for distinct kernel centres.
                    mu_x = reshape(x_tip(active) - Ex(active) + d, 1, 1, 1, []);
                    mu_y = reshape(y_tip(active) - Ey(active) + d, 1, 1, 1, []);
                    mu_z = reshape(z_tip(active) - Ez(active) + d, 1, 1, 1, []);
                    Kloc = K(mu_y, mu_x, mu_z);
                    weights = Kloc(Y, X, Z);
                end

                % Accumulate in the original order, including overlapping tips.
                for k = 1:numel(active)
                    j = active(k);
                    value = I(y_org, x_org, slices(j));
                    xr = x_m(j):x_M(j);
                    yr = y_m(j):y_M(j);
                    zr = z_m(j):z_M(j);
                    if use_matrix
                        if uniform
                            block = weights(yr - Ey(j) + d, xr - Ex(j) + d, zr - Ez(j) + d);
                        else
                            block = weights(yr - Ey(j) + d, xr - Ex(j) + d, zr - Ez(j) + d, k);
                        end
                        ksum(yr,xr,zr) = ksum(yr,xr,zr) + block;
                        Iwarped(yr,xr,zr) = Iwarped(yr,xr,zr) + value * block;
                    elseif warp_par.kernel_appl_meth == 2
                        Kloc = K(y_tip(j), x_tip(j), z_tip(j));
                        for x = xr
                            for y = yr
                                for z = zr
                                    weight = Kloc(y,x,z);
                                    ksum(y,x,z) = ksum(y,x,z) + weight;
                                    Iwarped(y,x,z) = Iwarped(y,x,z) + value * weight;
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    ksum(ksum == 0) = 1; % avoiding division by zero
    Iwarped(:, :, :) = floor(Iwarped(:, :, :)./ksum);
    im_warp_calc_time = toc;
    
end


